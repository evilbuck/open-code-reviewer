require "test_helper"

module Harness
  class ConfigTest < ActiveSupport::TestCase
    setup do
      @original_provider = Harness.config.credentials_provider
      @original_openai_key = RubyLLM.config.openai_api_key
      @original_openai_base = RubyLLM.config.openai_api_base
    end

    teardown do
      RubyLLM.configure do |c|
        c.openai_api_key = @original_openai_key
        c.openai_api_base = @original_openai_base
      end
      Harness.config.credentials_provider = @original_provider
      Harness.config.refresh_providers!
    end

    # A minimal duck-typed adapter implementing the contract. Real adapters
    # (host-side Rails-credentials, future multi-tenant DB) plug in the same
    # way: any object answering api_key + api_base.
    class StubAdapter
      def initialize(keys = {}, bases = {})
        @keys = keys
        @bases = bases
      end

      def api_key(id) = @keys[id.to_sym]
      def api_base(id) = @bases[id.to_sym]
    end

    test "uses the swappable credentials_provider to resolve keys" do
      Harness.config.credentials_provider = StubAdapter.new(openai: "sk-test-123")
      Harness.config.refresh_providers!

      assert_equal "sk-test-123", Harness.config.providers[:openai][:api_key]
    end

    test "configure_ruby_llm! pushes resolved keys into RubyLLM" do
      Harness.config.credentials_provider = StubAdapter.new(
        { openai: "sk-from-adapter" },
        { openai: "https://api.example.com/v1" }
      )
      Harness.config.configure_ruby_llm!

      assert_equal "sk-from-adapter", RubyLLM.config.openai_api_key
      assert_equal "https://api.example.com/v1", RubyLLM.config.openai_api_base
    end

    test "providers without a resolved key stay nil and are not pushed" do
      Harness.config.credentials_provider = StubAdapter.new({}) # nothing set
      Harness.config.configure_ruby_llm!

      assert_nil Harness.config.providers[:openai][:api_key]
      # RubyLLM keeps whatever it already had; we never clobber with nil.
      refute_equal "", RubyLLM.config.openai_api_key if RubyLLM.config.openai_api_key
    end

    test "default EnvCredentials adapter reads from ENV" do
      ENV["OPENAI_API_KEY"] = "sk-env-456"
      Harness.config.credentials_provider = Harness::Config::EnvCredentials.new
      Harness.config.refresh_providers!

      assert_equal "sk-env-456", Harness.config.providers[:openai][:api_key]
    ensure
      ENV.delete("OPENAI_API_KEY")
    end

    test "nil credentials_provider falls back to NullCredentials without raising" do
      Harness.config.credentials_provider = nil
      assert_nothing_raised { Harness.config.configure_ruby_llm! }
      assert_nil Harness.config.providers[:openai][:api_key]
    end

    test "to_h masks api keys" do
      Harness.config.credentials_provider = StubAdapter.new(openai: "sk-secretvalue")
      Harness.config.refresh_providers!

      rendered = Harness.config.to_h[:providers][:openai][:api_key]
      assert rendered.end_with?("…")
      refute rendered.include?("secretvalue")
    end
  end
end
