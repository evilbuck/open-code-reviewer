require "test_helper"

module Harness
  module Prompt
    class ResolverTest < ActiveSupport::TestCase
      setup do
        Harness::Prompt::Loader.discover!
      end

      test "resolves a code prompt when no DB override exists" do
        result = Harness::Prompt::Resolver.resolve("review.summary")
        assert_equal "review.summary", result.slug
        assert_equal 1, result.version
        assert_equal :code, result.source
        assert_match(/You are reviewing a code change/, result.body)
      end

      test "DB override wins when present and not expired" do
        Harness::PromptVersion.create!(
          slug: "review.summary",
          version: 99,
          body: "OVERRIDE BODY",
          format: "text"
        )
        result = Harness::Prompt::Resolver.resolve("review.summary")
        assert_equal 99, result.version
        assert_equal :db, result.source
        assert_equal "OVERRIDE BODY", result.body
      end

      test "expired DB override falls back to code" do
        Harness::PromptVersion.create!(
          slug: "review.summary",
          version: 99,
          body: "EXPIRED OVERRIDE",
          format: "text",
          expires_at: 1.day.ago
        )
        result = Harness::Prompt::Resolver.resolve("review.summary")
        assert_equal 1, result.version
        assert_equal :code, result.source
      end

      test "raises PromptNotFound for an unknown slug" do
        assert_raises(Harness::PromptNotFound) do
          Harness::Prompt::Resolver.resolve("does.not.exist")
        end
      end

      test "exists? returns true for known slugs" do
        assert Harness::Prompt::Resolver.exists?("review.summary")
        refute Harness::Prompt::Resolver.exists?("does.not.exist")
      end
    end
  end
end
