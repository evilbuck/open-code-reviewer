require "test_helper"

module Harness
  class Workflow
    class RunnerTest < ActiveSupport::TestCase
      setup do
        Harness::Prompt::Loader.discover!
        Harness::Workflow.reset!
      end

      teardown do
        Harness::Workflow.reset!
        restore_chat
      end

      # Stub the chat class so every `Harness::Chat.new` returns an object
      # whose #call returns our canned response. We override the class
      # method .new, not the const, so the rest of Harness::Chat is intact.
      def stub_chat(prompt_tokens: 10, completion_tokens: 20, error: nil)
        response = Harness::Chat::Response.new(
          output: "ok",
          usage: {
            prompt_tokens: prompt_tokens,
            completion_tokens: completion_tokens,
            latency_ms: 1,
            cost_usd: Harness::Pricer.cost_usd(
              model: "openai/gpt-5.2",
              prompt_tokens: prompt_tokens,
              completion_tokens: completion_tokens
            )
          },
          error: error,
          started_at: Time.current,
          finished_at: Time.current
        )
        Harness::Chat.singleton_class.send(:define_method, :new) do |*_args, **_kwargs|
          obj = Object.new
          obj.define_singleton_method(:call) { response }
          obj
        end
      end

      def restore_chat
        Harness::Chat.singleton_class.send(:remove_method, :new) if Harness::Chat.singleton_class.method_defined?(:new, false) == false
        # Use a safe removal: only if the singleton's `new` was overridden.
        # The class's own new still exists; we only removed the singleton override.
        begin
          Harness::Chat.singleton_class.send(:remove_method, :new)
        rescue NameError
          # Already removed
        end
      end

      test "runs a single-step workflow and records a Run + RunStep" do
        stub_chat
        Harness::Workflow.define :test_simple do
          step :summarize, uses: "review.summary", model: "openai/gpt-5.2"
        end

        result = Harness::Workflow.find(:test_simple).run(input: { repo: "x", branch: "main", diff: "y" })
        assert result.ok?
        assert_equal 1, result.steps.size
        assert_equal :summarize, result.steps.first.name

        run = Harness::Run.last
        assert_equal "test_simple", run.workflow_slug
        assert_equal "succeeded", run.status
        assert_equal 1, run.steps.count
        step = run.steps.first
        assert_equal "summarize", step.name
        assert_equal "review.summary", step.prompt_slug
        assert_equal 1, step.prompt_version
        assert_equal "openai/gpt-5.2", step.model
        assert_equal 10, step.prompt_tokens
        assert_equal 20, step.completion_tokens
        assert step.cost_usd.present?
      end

      test "predecessor_ids are recorded for the second step" do
        stub_chat
        Harness::Workflow.define :test_chain do
          step :first, uses: "review.summary", model: "openai/gpt-5.2"
          step :second, uses: "review.summary", model: "openai/gpt-5.2"
        end

        result = Harness::Workflow.find(:test_chain).run(input: { repo: "x", diff: "y" })
        assert result.ok?
        run = Harness::Run.last
        second = run.steps.find_by(name: "second")
        assert_equal [ "first" ], second.predecessor_ids
      end

      test "marks a run failed when a step raises" do
        stub_chat(error: StandardError.new("network down"))
        Harness::Workflow.define :test_fail do
          step :first, uses: "review.summary", model: "openai/gpt-5.2"
          step :second, uses: "review.summary", model: "openai/gpt-5.2"
        end

        result = Harness::Workflow.find(:test_fail).run(input: {})
        refute result.ok?
        assert_equal "failed", Harness::Run.last.status
        # Stops on first failure — only one step recorded.
        assert_equal 1, result.steps.size
      end
    end
  end
end
