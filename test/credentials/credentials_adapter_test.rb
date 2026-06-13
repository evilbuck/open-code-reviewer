require "test_helper"
require "ostruct"

# Host-side credential adapter contract. These adapters live OUTSIDE the
# harness engine (engine = open source; the multi-tenant key source is
# proprietary). The engine only knows the duck type:
#   api_key(provider_id)  -> String | nil
#   api_base(provider_id) -> String | nil
#
# Today's implementation reads Rails encrypted credentials. The future
# multi-tenant implementation will subclass Credentials::Base the same way
# and swap in via config/initializers/harness.rb.
class CredentialsAdapterTest < ActiveSupport::TestCase
  test "RailsCredentials reads openai key from credentials.llm" do
    adapter = Credentials::RailsCredentials.new(llm: { openai_api_key: "sk-from-creds" })
    assert_equal "sk-from-creds", adapter.api_key(:openai)
  end

  test "RailsCredentials returns nil for an unset provider" do
    adapter = Credentials::RailsCredentials.new(llm: {})
    assert_nil adapter.api_key(:openai)
    assert_nil adapter.api_base(:openai)
  end

  test "RailsCredentials resolves base_url for OpenAI-compatible providers" do
    adapter = Credentials::RailsCredentials.new(
      llm: { minimax_api_key: "mm-key", minimax_api_base: "https://api.minimax.io/v1" }
    )
    assert_equal "mm-key", adapter.api_key(:minimax)
    assert_equal "https://api.minimax.io/v1", adapter.api_base(:minimax)
  end

  test "RailsCredentials without an injected llm reads Rails.application.credentials" do
    # The production path: no test injection, fall through to the app's
    # encrypted credentials. We assert the wiring rather than the value.
    adapter = Credentials::RailsCredentials.new
    assert_equal(
      Rails.application.credentials.llm&.dig(:openai_api_key),
      adapter.api_key(:openai)
    )
  end

  test "Credentials::Base documents the contract via NotImplementedError" do
    assert_raises(NotImplementedError) { Credentials::Base.new.api_key(:openai) }
    assert_raises(NotImplementedError) { Credentials::Base.new.api_base(:openai) }
  end

  test "adapter plugs into Harness.config and reaches RubyLLM" do
    original_provider = Harness.config.credentials_provider
    original_key = RubyLLM.config.openai_api_key
    Harness.config.credentials_provider = Credentials::RailsCredentials.new(
      llm: { openai_api_key: "sk-wired-through" }
    )
    Harness.config.configure_ruby_llm!

    assert_equal "sk-wired-through", RubyLLM.config.openai_api_key
  ensure
    RubyLLM.configure { |c| c.openai_api_key = original_key }
    Harness.config.credentials_provider = original_provider
    Harness.config.refresh_providers!
  end
end
