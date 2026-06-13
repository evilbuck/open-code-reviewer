module Harness
  # Configuration object for the harness. Resolves provider keys + base URLs
  # through a swappable {credentials_provider} (an adapter) and exposes a
  # simple `providers` hash that the rest of the engine can iterate.
  #
  # The credential adapter is the seam for future multi-tenant key sources
  # (encrypted DB, per-org vault, etc.). It lives OUTSIDE the engine and is
  # injected by the host app; the engine only defines the contract.
  #
  # Contract (duck-typed):
  #   api_key(provider_id)  -> String or nil
  #   api_base(provider_id) -> String or nil
  # Any object (or lambda returning a Hash) that answers those two methods is
  # a valid credentials provider.
  class Config
    # Per-provider metadata. `attr` is the RubyLLM Configuration setter the
    # resolved key/base is pushed into. `env_key`/`env_base` are the fallback
    # ENV names used by the built-in EnvCredentials adapter.
    PROVIDER_KEYS = {
      openai: {
        attr: :openai,
        env_key: "OPENAI_API_KEY",
        env_base: nil,
        adapter: :openai
      },
      xai: {
        attr: :xai,
        env_key: "XAI_API_KEY",
        env_base: "XAI_API_BASE",
        adapter: :openai
      },
      minimax: {
        attr: :minimax,
        env_key: "MINIMAX_API_KEY",
        env_base: "MINIMAX_API_BASE",
        adapter: :minimax
      },
      openrouter: {
        attr: :openrouter,
        env_key: "OPENROUTER_API_KEY",
        env_base: nil,
        adapter: :openrouter
      },
      "zai-coding-plan": {
        attr: :openai,
        env_key: "ZAI_API_KEY",
        env_base: "ZAI_API_BASE",
        adapter: :openai
      }
    }.freeze

    attr_reader :providers, :default_model, :pricing_path, :prompt_paths
    attr_accessor :credentials_provider

    def initialize
      @providers = {}
      @prompt_paths = []
      @credentials_provider = EnvCredentials.new
      @default_model = ENV.fetch("HARNESS_DEFAULT_MODEL", "openai/gpt-5.2")
      @pricing_path = nil # resolved by Pricer from the engine root
    end

    def provider(id)
      providers.fetch(id.to_sym) { providers[id.to_s] }
    end

    def add_prompt_path(path)
      @prompt_paths << path.to_s
    end

    # Resolve provider keys via the configured credentials adapter and push
    # them into RubyLLM's Configuration. Idempotent: safe to call at every
    # boot. Providers with no resolved key are skipped so RubyLLM keeps any
    # key it already holds.
    #
    # The built-in adapters only know `api_key`/`api_base` for the five
    # registered providers; custom adapters can extend this by returning
    # values for the same provider ids.
    def configure_ruby_llm!
      refresh_providers!
      RubyLLM.configure do |c|
        PROVIDER_KEYS.each do |id, spec|
          api_key = resolve(:api_key, id)
          base_url = resolve(:api_base, id)
          attr = spec[:attr]
          c.public_send("#{attr}_api_key=", api_key) if api_key
          c.public_send("#{attr}_api_base=", base_url) if base_url
        end
      end
    end

    # Re-read provider keys from the adapter into the cached `providers` hash.
    def refresh_providers!
      PROVIDER_KEYS.each do |id, spec|
        api_key = resolve(:api_key, id)
        base_url = resolve(:api_base, id)
        @providers[id] = {
          api_key: api_key,
          base_url: base_url,
          adapter: spec[:adapter]
        }
      end
      @providers
    end

    def to_h
      {
        providers: providers.transform_values { |p| { api_key: p[:api_key].to_s[0, 4] + "…", base_url: p[:base_url] } },
        default_model: default_model,
        prompt_paths: prompt_paths
      }
    end

    private

    def resolve(kind, provider_id)
      adapter = credentials_provider || NullCredentials
      return nil unless adapter.respond_to?(kind)

      adapter.public_send(kind, provider_id)
    end

    # Built-in default: read from ENV. Keeps the engine working standalone
    # (e.g. in tests) with no host wiring. Host apps override via
    # `Harness.config.credentials_provider = MyAdapter.new`.
    class EnvCredentials
      def api_key(provider_id)
        ENV[Harness::Config::PROVIDER_KEYS.dig(provider_id.to_sym, :env_key).to_s]
      end

      def api_base(provider_id)
        env_base = Harness::Config::PROVIDER_KEYS.dig(provider_id.to_sym, :env_base)
        env_base ? ENV[env_base] : nil
      end
    end

    # No-op fallback so a nil credentials_provider never raises.
    module NullCredentials
      def self.api_key(*) = nil
      def self.api_base(*) = nil
    end
  end

  class << self
    def config
      @config ||= build_config
    end

    def reset_config!
      @config = nil
    end

    private

    def build_config
      config = Config.new
      # Add the engine's own app/prompts directory as the default path.
      default_path = Engine.root.join("app/prompts")
      config.add_prompt_path(default_path) if default_path.exist?
      config
    end
  end
end
