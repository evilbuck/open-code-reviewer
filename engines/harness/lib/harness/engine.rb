require "rails"
require "active_model/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"

module Harness
  class Engine < ::Rails::Engine
    isolate_namespace Harness

    config.generators do |g|
      g.test_framework :minitest, fixture: false
      g.fixture_replacement nil
      g.assets false
      g.helper false
    end

    # Engine migrations live under db/migrate. Wire them into the host's
    # migrator so `rails db:migrate` picks them up.
    initializer "harness.append_migrations", before: "active_record.maintain_test_schema" do |app|
      config.paths["db/migrate"].expanded.each do |engine_path|
        path_str = engine_path.to_s
        next if app.config.paths["db/migrate"].to_a.include?(path_str)
        app.config.paths["db/migrate"] << path_str
      end
    end

    # RubyLLM 1.7+ has two AR-integration paths: the new association-based
    # `acts_as_*` macros (default in 2.0) and the legacy string-class macros.
    # The railtie's `ruby_llm.active_record` initializer branches on
    # `config.use_new_acts_as` and warns at every boot when the legacy path
    # is selected. Set the flag here so the warning stops and we are
    # forward-compatible with 2.0. This engine does not use the AR macros
    # itself; the flag is safe to set regardless.
    initializer "harness.ruby_llm", before: "ruby_llm.active_record" do
      RubyLLM.configure { |c| c.use_new_acts_as = true }
    end

    # The harness ships its own Anthropic-compatible provider class for
    # MiniMax (engines/harness/lib/harness/providers/minimax.rb). Register
    # it with RubyLLM at boot so workflows can address it as
    # `provider: :minimax` and `Harness::Chat` can resolve it through
    # `RubyLLM::Provider.resolve(:minimax)`.
    initializer "harness.minimax_provider" do
      require "harness/providers/minimax"
      RubyLLM::Provider.register :minimax, Harness::Providers::Minimax
    end

    # Code prompts under app/prompts/ get discovered by Harness::Prompt::Loader
    # at boot. The path is the engine's own app/prompts, but host apps can
    # add additional paths via Harness.config.prompt_paths.
    initializer "harness.prompt_loader" do
      config.after_initialize do
        Harness::Prompt::Loader.discover!
      end
    end
  end
end
