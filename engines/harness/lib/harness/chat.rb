module Harness
  # Thin wrapper around RubyLLM.chat. Captures tokens, cost, and latency.
  # Does NOT persist a RunStep row — that's the Runner's job, so the same
  # Chat call can be used outside a workflow (e.g. ad-hoc eval scripts).
  class Chat
    Response = Struct.new(:output, :usage, :error, :started_at, :finished_at, keyword_init: true) do
      def ok?
        error.nil?
      end
    end

    attr_reader :model, :prompt_body, :input, :prompt_slug, :prompt_version, :prompt_source

    def initialize(model:, prompt_body:, input: {}, prompt_slug: nil, prompt_version: nil, prompt_source: "code")
      @model = model
      @prompt_body = prompt_body
      @input = input || {}
      @prompt_slug = prompt_slug
      @prompt_version = prompt_version
      @prompt_source = prompt_source
    end

    def call
      started_at = Time.current
      response = perform_chat
      finished_at = Time.current

      prompt_tokens = extract_input_tokens(response)
      completion_tokens = extract_output_tokens(response)
      usage = {
        prompt_tokens: prompt_tokens,
        completion_tokens: completion_tokens,
        latency_ms: ((finished_at - started_at) * 1000).round
      }
      usage[:cost_usd] = begin
        Harness::Pricer.cost_usd(
          model: model,
          prompt_tokens: prompt_tokens,
          completion_tokens: completion_tokens
        )
      rescue Harness::Pricer::UnknownModel
        nil
      end

      Response.new(
        output: extract_output(response),
        usage: usage,
        error: nil,
        started_at: started_at,
        finished_at: finished_at
      )
    rescue StandardError => e
      Response.new(
        output: nil,
        usage: { prompt_tokens: 0, completion_tokens: 0, latency_ms: ((Time.current - started_at) * 1000).round, cost_usd: nil },
        error: e,
        started_at: started_at,
        finished_at: Time.current
      )
    end

    private

    def perform_chat
      provider_id, model_id = model.to_s.split("/", 2)
      # Pass provider so the harness's "openai/xai/zai-coding-plan/..." namespace
      # maps cleanly to RubyLLM's provider registry.
      chat = ::RubyLLM.chat(model: model_id || provider_id, provider: provider_id)
      chat = chat.with_instructions(prompt_body) if prompt_body.present?
      chat.ask(format_input)
    end

    def format_input
      return input if input.is_a?(String)
      input.is_a?(Hash) ? input.to_json : input.to_s
    end

    def extract_output(response)
      return response.content if response.respond_to?(:content)
      return response[:content] if response.is_a?(Hash)
      response.to_s
    end

    # RubyLLM 1.x exposes input_tokens / output_tokens on the response object.
    def extract_input_tokens(response)
      if response.respond_to?(:input_tokens)
        response.input_tokens.to_i
      elsif response.is_a?(Hash)
        (response[:input_tokens] || response[:prompt_tokens] || 0).to_i
      else
        0
      end
    end

    def extract_output_tokens(response)
      if response.respond_to?(:output_tokens)
        response.output_tokens.to_i
      elsif response.is_a?(Hash)
        (response[:output_tokens] || response[:completion_tokens] || 0).to_i
      else
        0
      end
    end
  end
end
