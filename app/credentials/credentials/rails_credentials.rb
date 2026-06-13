# frozen_string_literal: true

module Credentials
  # Reads provider API keys + base URLs from Rails encrypted credentials.
  #
  # Credential layout (config/credentials.yml.enc):
  #
  #   llm:
  #     openai_api_key: sk-...
  #     openai_api_base: https://...        # optional
  #     minimax_api_key: ...
  #     minimax_api_base: https://...
  #     ...
  #
  # The provider_id-to-credential-key mapping mirrors the harness engine's
  # PROVIDER_KEYS env names (e.g. provider :minimax -> "minimax_api_key"),
  # so the same names work in credentials and in ENV.
  #
  # Constructor accepts an injected `llm:` hash so tests can run without
  # touching real encrypted credentials. In production it falls through to
  # Rails.application.credentials.llm.
  class RailsCredentials < Base
    def initialize(llm: nil)
      @llm_override = llm
    end

    def api_key(provider_id)
      lookup(credential_key(provider_id))
    end

    def api_base(provider_id)
      base_attr = Harness::Config::PROVIDER_KEYS.dig(provider_id.to_sym, :env_base)
      return nil unless base_attr

      lookup(base_attr.downcase)
    end

    private

    # "<provider>_api_key" from the harness PROVIDER_KEYS env_key,
    # lowercased to match the credential convention (openai -> "openai_api_key").
    def credential_key(provider_id)
      Harness::Config::PROVIDER_KEYS.dig(provider_id.to_sym, :env_key)&.downcase
    end

    # Tolerant to ActiveSupport::OrderedOptions (real credentials, keyed by
    # either symbol or string) and plain Hashes (tests, keyed by symbol).
    def lookup(name)
      return nil unless name

      store = llm
      store[name.to_sym] || store[name.to_s] || store[name]
    end

    def llm
      @llm_override || Rails.application.credentials.llm || {}
    end
  end
end
