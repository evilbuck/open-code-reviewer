# frozen_string_literal: true

# Wires the host's credential adapter into the open-source harness engine.
#
# The engine only defines the swappable contract
# (Harness.config.credentials_provider + configure_ruby_llm!); the actual key
# source is proprietary to this app and lives in app/credentials/. Today we
# read Rails encrypted credentials; a future multi-tenant encrypted-DB
# adapter will subclass Credentials::Base and swap in here.
Rails.application.config.after_initialize do
  Harness.config.credentials_provider = Credentials::RailsCredentials.new
  Harness.config.configure_ruby_llm!
end
