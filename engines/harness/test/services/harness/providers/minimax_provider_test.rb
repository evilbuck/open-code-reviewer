require "test_helper"

module Harness
  module Providers
    # The harness engine ships a tiny Anthropic-compatible provider class for
    # MiniMax so workflows can address it as `provider: :minimax`. These tests
    # pin the contract: the class is registered under :minimax, inherits
    # Anthropic's wire format (so messages + tools + streaming Just Work), and
    # reads its own key/base from `RubyLLM.config.minimax_api_key/base` instead
    # of clobbering OpenAI's.
    class MinimaxProviderTest < ActiveSupport::TestCase
      test "registered as :minimax in RubyLLM" do
        klass = RubyLLM::Provider.resolve(:minimax)
        assert klass, "expected :minimax to resolve via RubyLLM::Provider"
        assert_includes klass.ancestors, RubyLLM::Providers::Anthropic
      end

      test "configures against minimax_api_key and minimax_api_base" do
        RubyLLM.configure do |c|
          c.minimax_api_key = "minimax-test-key"
          c.minimax_api_base = "https://api.minimax.example"
        end

        provider = RubyLLM::Provider.resolve(:minimax).new(RubyLLM.config)

        assert provider.configured?
        assert_equal "https://api.minimax.example", provider.api_base
        assert_equal "minimax-test-key", provider.headers["x-api-key"]
        assert_equal "2023-06-01", provider.headers["anthropic-version"]
      end

      test "defaults api_base to https://api.minimax.io/anthropic when unset" do
        RubyLLM.configure do |c|
          c.minimax_api_key = "minimax-test-key"
          c.minimax_api_base = nil
        end

        provider = RubyLLM::Provider.resolve(:minimax).new(RubyLLM.config)

        assert_equal "https://api.minimax.io/anthropic", provider.api_base
      end

      test "does not write into openai_api_key" do
        # Regression guard: the previous wiring (attr: :openai in PROVIDER_KEYS)
        # shoved the MiniMax key into openai_api_key, which would clobber the
        # real OpenAI key when both providers are configured.
        RubyLLM.configure do |c|
          c.minimax_api_key = "minimax-test-key"
          c.minimax_api_base = "https://api.minimax.example"
          c.openai_api_key = "openai-test-key"
        end

        assert_equal "openai-test-key", RubyLLM.config.openai_api_key
      end
    end
  end
end
