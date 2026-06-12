require "test_helper"
require "tmpdir"

module Harness
  module Prompt
    class LoaderTest < ActiveSupport::TestCase
      test "discovers a code prompt" do
        Harness::Prompt::Loader.discover!
        assert_includes Harness::Prompt::Loader.known_slugs, "review.summary"
      end

      test "registry contains body, version, and format" do
        Harness::Prompt::Loader.discover!
        entry = Harness::Prompt::Loader.lookup("review.summary")
        assert_equal "review.summary", entry[:slug]
        assert_equal 1, entry[:version]
        assert_equal "text", entry[:format]
        assert_match(/code change/, entry[:body])
      end

      test "picks the highest version when multiple exist" do
        Dir.mktmpdir do |dir|
          path = Pathname.new(dir)
          slug_dir = path.join("cat", "sub")
          FileUtils.mkdir_p(slug_dir)
          File.write(slug_dir.join("v1.md.erb"), "first")
          File.write(slug_dir.join("v3.md.erb"), "third")
          File.write(slug_dir.join("v2.md.erb"), "second")
          Harness::Prompt::Loader.instance_variable_set(:@registry, nil)
          original = Harness.config.prompt_paths.dup
          Harness.config.add_prompt_path(path)
          begin
            Harness::Prompt::Loader.discover!
            entry = Harness::Prompt::Loader.lookup("cat.sub")
            assert_equal 3, entry[:version]
            assert_equal "third", entry[:body]
          ensure
            Harness.config.instance_variable_set(:@prompt_paths, original)
            Harness::Prompt::Loader.instance_variable_set(:@registry, nil)
          end
        end
      end
    end
  end
end
