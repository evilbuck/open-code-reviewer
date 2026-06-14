# frozen_string_literal: true

module Harness
  module Providers
    # Anthropic-compatible adapter for MiniMax.
    #
    # MiniMax exposes an Anthropic-shaped API
    # (https://platform.minimax.io/docs/api-reference/text-anthropic-api) —
    # same `x-api-key` + `anthropic-version` headers, same `v1/messages`
    # endpoint, same request/response shape. We subclass Anthropic so we
    # inherit the entire message-rendering, tool-calling, and streaming
    # pipeline and only override the wire-level details:
    #
    #   * `api_base` — read from `RubyLLM.config.minimax_api_base`, default
    #     to the documented public endpoint
    #     (`https://api.minimax.io/anthropic`).
    #   * `headers` — read `x-api-key` from `RubyLLM.config.minimax_api_key`
    #     instead of the Anthropic key.
    #
    # The harness engine registers this class with RubyLLM at boot
    # (Harness::Engine) under the slug `:minimax` so workflows can
    # address it as `provider: :minimax`.
    class Minimax < RubyLLM::Providers::Anthropic
      DEFAULT_API_BASE = "https://api.minimax.io/anthropic"

      def api_base
        @config.minimax_api_base || DEFAULT_API_BASE
      end

      def headers
        {
          "x-api-key" => @config.minimax_api_key,
          "anthropic-version" => "2023-06-01"
        }
      end

      class << self
        def configuration_options
          %i[minimax_api_key minimax_api_base]
        end

        def configuration_requirements
          %i[minimax_api_key]
        end
      end
    end
  end
end
