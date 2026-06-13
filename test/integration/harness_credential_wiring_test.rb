require "test_helper"

# Verifies the boot-time wiring in config/initializers/harness.rb:
#   - the host's Credentials::RailsCredentials adapter is plugged into
#     Harness.config.credentials_provider
#   - the credential key reaches RubyLLM at boot via configure_ruby_llm!
#
# This is the integration seam between the open-source engine contract and
# the proprietary host adapter. If the initializer is removed or renamed,
# review jobs will fail with OpenAI API key errors again.
class HarnessCredentialWiringTest < ActiveSupport::TestCase
  test "boot wires the Rails credentials adapter into the harness" do
    assert_instance_of Credentials::RailsCredentials,
                         Harness.config.credentials_provider
  end

  test "boot pushes the openai credential into RubyLLM" do
    credential_key = Rails.application.credentials.llm&.dig(:openai_api_key)

    if credential_key
      assert_equal credential_key, RubyLLM.config.openai_api_key
    else
      # No credential configured in this environment; the provider should at
      # least be populated (not still empty from a pre-wire state).
      refute_nil Harness.config.providers[:openai]
    end
  end

  test "Harness.config.providers is populated at boot (not deferred)" do
    # configure_ruby_llm! calls refresh_providers!, so the cache is warm.
    assert Harness.config.providers.key?(:openai),
           "expected :openai in Harness.config.providers after boot"
  end
end
