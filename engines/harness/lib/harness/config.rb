module Harness
  # Configuration object for the harness. Reads provider keys + base URLs
  # from ENV at first access, caches the result, and exposes a simple
  # `providers` hash that the rest of the engine can iterate.
  class Config
    PROVIDER_KEYS = {
      openai: {
        env_key: "OPENAI_API_KEY",
        env_base: nil, # use the gem default
        adapter: :openai
      },
      xai: {
        env_key: "XAI_API_KEY",
        env_base: "XAI_API_BASE",
        adapter: :openai
      },
      minimax: {
        env_key: "MINIMAX_API_KEY",
        env_base: "MINIMAX_API_BASE",
        adapter: :openai
      },
      openrouter: {
        env_key: "OPENROUTER_API_KEY",
        env_base: nil,
        adapter: :openrouter
      },
      "zai-coding-plan": {
        env_key: "ZAI_API_KEY",
        env_base: "ZAI_API_BASE",
        adapter: :openai
      }
    }.freeze

    attr_reader :providers, :default_model, :pricing_path, :prompt_paths

    def initialize
      @providers = {}
      @prompt_paths = []
      @default_model = ENV.fetch("HARNESS_DEFAULT_MODEL", "openai/gpt-5.2")
      @pricing_path = nil # resolved by Pricer from the engine root
    end

    def provider(id)
      providers.fetch(id.to_sym) { providers[id.to_s] }
    end

    def add_prompt_path(path)
      @prompt_paths << path.to_s
    end

    def to_h
      {
        providers: providers.transform_values { |p| { api_key: p[:api_key].to_s[0, 4] + "…", base_url: p[:base_url] } },
        default_model: default_model,
        prompt_paths: prompt_paths
      }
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
      Config::PROVIDER_KEYS.each do |id, spec|
        api_key = ENV[spec[:env_key]]
        base_url = spec[:env_base] ? ENV[spec[:env_base]] : nil
        config.providers[id] = {
          api_key: api_key,
          base_url: base_url,
          adapter: spec[:adapter]
        }
      end
      # Add the engine's own app/prompts directory as the default path.
      default_path = Engine.root.join("app/prompts")
      config.add_prompt_path(default_path) if default_path.exist?
      config
    end
  end
end
