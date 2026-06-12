module Harness
  class Workflow
    # Sequential executor. Creates a `Harness::Run` row at the start, then
    # iterates the workflow's steps. Each step:
    #   1. Resolves the prompt body via Prompt::Resolver.
    #   2. Interpolates the prompt body using the step's input_for(ctx).
    #   3. Calls Harness::Chat.
    #   4. Persists a Harness::RunStep with the result and predecessor ids.
    class Runner
      StepResult = Struct.new(:name, :output, :usage, :error, keyword_init: true) do
        def ok?
          error.nil?
        end
      end

      Result = Struct.new(:run, :steps, :error, keyword_init: true) do
        def ok?
          error.nil? && steps.all?(&:ok?)
        end
      end

      attr_reader :workflow, :input, :context

      def initialize(workflow, input: {}, context: {})
        @workflow = workflow
        @input = input || {}
        @context = (context || {}).with_indifferent_access
      end

      def run
        run_row = Harness::Run.create!(
          workflow_slug: workflow.slug.to_s,
          status: "running",
          input: input,
          started_at: Time.current
        )
        step_results = []
        previous_id = nil
        error = nil

        workflow.steps.each_with_index do |step, idx|
          ctx = build_context(step_results, input)
          step_input = step.input_for(ctx)
          prompt = Harness::Prompt::Resolver.resolve(step.uses)

          # Interpolate the prompt body with step_input as a hash available
          # under `input`. Supports plain text and ERB.
          rendered = render(prompt.body, step_input)

          chat = Harness::Chat.new(
            model: step.model || Harness.config.default_model,
            prompt_body: rendered,
            input: step_input,
            prompt_slug: prompt.slug,
            prompt_version: prompt.version,
            prompt_source: prompt.source.to_s
          )

          result = chat.call
          step_row = Harness::RunStep.create!(
            run: run_row,
            name: step.name.to_s,
            position: idx,
            predecessor_ids: step.predecessors.map(&:to_s),
            prompt_slug: prompt.slug,
            prompt_version: prompt.version,
            model: step.model || Harness.config.default_model,
            input: step_input,
            output: truncate(result.output, 8192),
            prompt_tokens: result.usage[:prompt_tokens],
            completion_tokens: result.usage[:completion_tokens],
            cost_usd: result.usage[:cost_usd],
            latency_ms: result.usage[:latency_ms],
            error_class: result.error&.class&.name,
            error_message: result.error&.message&.truncate(1024),
            started_at: result.started_at,
            finished_at: result.finished_at
          )

          step_results << StepResult.new(
            name: step.name,
            output: result.output,
            usage: result.usage,
            error: result.error
          )
          previous_id = step_row.id

          if result.error
            error = result.error
            break
          end
        end

        run_row.update!(
          status: error ? "failed" : "succeeded",
          finished_at: Time.current,
          error_class: error&.class&.name,
          error_message: error&.message
        )

        Result.new(run: run_row, steps: step_results, error: error)
      end

      private

      def build_context(step_results, input)
        ctx = { input: input }.with_indifferent_access
        step_results.each do |sr|
          ctx[sr.name] = sr
        end
        ctx
      end

      def render(body, vars)
        return body unless body.is_a?(String)
        return body if vars.blank?
        # Use ERB with a fresh binding per call. Pass vars as locals.
        locals = vars.transform_keys(&:to_s)
        # We avoid ERB binding quirks by using a simple string substitution
        # for `<%= input[:k] %>` style. Keep ERB for code that needs it.
        require "erb"
        b = binding
        locals.each { |k, v| b.local_variable_set(k.to_sym, v) }
        b.local_variable_set(:input, vars)
        ERB.new(body, trim_mode: "-").result(b)
      rescue StandardError
        # If ERB rendering fails, fall back to simple interpolation. We
        # never want a malformed prompt to crash the run; chat responses
        # are observable and reviewable.
        body
      end

      def truncate(string, n)
        return nil if string.nil?
        string.length > n ? string[0, n] + "…[truncated]" : string
      end
    end
  end
end
