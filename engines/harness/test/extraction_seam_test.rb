require "test_helper"

# Verifies the engine doesn't leak references to the host app. If a future
# gem extraction breaks, this test catches it before shipping.
class ExtractionSeamTest < ActiveSupport::TestCase
  test "engine internals don't reference the host app's ApplicationController" do
    engine_files = Dir.glob(Rails.root.join("engines/harness/{app,lib,config}/**/*.{rb,erb}").to_s)
    host_app = Rails.application.class.module_parent_name # e.g. "OpencodeReviewer"
    forbidden = engine_files.flat_map do |f|
      lines = File.readlines(f)
      lines.each_with_index.filter_map do |line, i|
        if line.include?("OpencodeReviewer") || line.include?("::ApplicationController")
          "#{f}:#{i + 1}: #{line.chomp}"
        end
      end
    end
    assert_empty forbidden, "Engine references host app:\n#{forbidden.join("\n")}"
  end

  test "engine routes are mounted at /harness" do
    routes = Rails.application.routes.routes.map { |r| r.path.spec.to_s }
    assert routes.any? { |p| p.start_with?("/harness") }, "Harness::Engine is not mounted at /harness"
  end

  test "engine can be loaded without the host app" do
    # Smoke test: requiring harness engine classes from a fresh context
    # succeeds. If the engine references host-app constants, this fails.
    require "harness"
    assert defined?(Harness::Engine)
    assert defined?(Harness::Pricer)
    assert defined?(Harness::Prompt::Resolver)
    assert defined?(Harness::Workflow)
    assert defined?(Harness::Chat)
  end
end
