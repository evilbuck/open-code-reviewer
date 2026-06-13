require "test_helper"

module Harness
  # The minimax provider entry in PROVIDER_KEYS must:
  #   - resolve its own attr (minimax_api_key / minimax_api_base), NOT openai's
  #     (the old wiring clobbered openai keys when both providers were set)
  #   - declare the new Minimax adapter as the provider to register
  #   - keep the env_key naming (`MINIMAX_API_KEY`) so existing ENV-based
  #     deployments keep working
  class ConfigMinimaxTest < ActiveSupport::TestCase
    class StubAdapter
      def initialize(keys = {}, bases = {})
        @keys = keys
        @bases = bases
      end

      def api_key(id) = @keys[id.to_sym]
      def api_base(id) = @bases[id.to_sym]
    end

    setup do
      @original_provider = Harness.config.credentials_provider
      @original_key = RubyLLM.config.minimax_api_key
      @original_base = RubyLLM.config.minimax_api_base
    end

    teardown do
      RubyLLM.configure do |c|
        c.minimax_api_key = @original_key
        c.minimax_api_base = @original_base
      end
      Harness.config.credentials_provider = @original_provider
      Harness.config.refresh_providers!
    end

    test "PROVIDER_KEYS minimax entry uses its own attr and the minimax adapter" do
      spec = Harness::Config::PROVIDER_KEYS[:minimax]
      assert_equal :minimax, spec[:attr]
      assert_equal :minimax, spec[:adapter]
    end

    test "configure_ruby_llm! pushes minimax key/base into RubyLLM.minimax_*" do
      Harness.config.credentials_provider = StubAdapter.new(
        { minimax: "minimax-secret" },
        { minimax: "https://api.minimax.example" }
      )
      Harness.config.configure_ruby_llm!

      assert_equal "minimax-secret", RubyLLM.config.minimax_api_key
      assert_equal "https://api.minimax.example", RubyLLM.config.minimax_api_base
    end

    test "configure_ruby_llm! does not clobber openai_api_key with the minimax key" do
      original_openai = RubyLLM.config.openai_api_key
      Harness.config.credentials_provider = StubAdapter.new(
        { openai: "openai-secret", minimax: "minimax-secret" },
        { openai: nil, minimax: "https://api.minimax.example" }
      )
      Harness.config.configure_ruby_llm!

      assert_equal "openai-secret", RubyLLM.config.openai_api_key
      assert_equal "minimax-secret", RubyLLM.config.minimax_api_key
    ensure
      RubyLLM.configure { |c| c.openai_api_key = original_openai }
    end
  end
end
