require "test_helper"

module Harness
  class PromptVersionsControllerTest < ActionDispatch::IntegrationTest
    setup do
      Harness::Prompt::Loader.discover!
    end

    test "GET /harness/prompt_versions lists code prompts" do
      get "/harness/prompt_versions"
      assert_response :success
      assert_match(/review\.summary/, @response.body)
    end

    test "POST creates a new DB override" do
      patch "/harness/prompt_versions/review.summary", params: { body: "OVERRIDE", format: "text", notes: "test" }
      assert_response :redirect
      pv = Harness::PromptVersion.find_by(slug: "review.summary")
      assert pv
      assert_equal "OVERRIDE", pv.body
      assert_equal 1, pv.version # first override
    end

    test "GET /harness/prompt_versions/review.summary/edit shows the form" do
      get "/harness/prompt_versions/review.summary/edit"
      assert_response :success
      assert_match(/Override/, @response.body)
    end
  end
end
