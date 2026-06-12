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
