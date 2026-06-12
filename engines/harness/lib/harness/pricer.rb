module Harness
  # Looks up token costs from the vendored pricing YAML. Adding a model =
  # adding a row in config/pricing.yml. No code change.
  class Pricer
    class UnknownModel < Error; end

    class << self
      def cost_usd(model:, prompt_tokens:, completion_tokens:)
        rates = rates_for(model)
        prompt_cost = (prompt_tokens.to_i / 1_000_000.0) * rates[:prompt]
        completion_cost = (completion_tokens.to_i / 1_000_000.0) * rates[:completion]
        (prompt_cost + completion_cost).round(6)
      end

      def rates_for(model)
        row = data.dig("pricing", model.to_s)
        raise UnknownModel, "no pricing for #{model.inspect}" unless row
        { prompt: row["prompt"].to_f, completion: row["completion"].to_f }
      end

      def data
        @data ||= load_data
      end

      def reload!
        @data = nil
      end

      def pricing_path
        Harness::Engine.root.join("config", "pricing.yml")
      end

      private

      def load_data
        path = pricing_path
        if path.exist?
          require "yaml"
          YAML.safe_load_file(path, permitted_classes: [], aliases: false) || {}
        else
          {}
        end
      end
    end
  end
end
