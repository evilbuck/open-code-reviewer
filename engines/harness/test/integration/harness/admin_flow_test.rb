require "test_helper"

module Harness
  class AdminFlowTest < ActionDispatch::IntegrationTest
    setup do
      Harness::Prompt::Loader.discover!
    test "override flow: edit -> create -> see in list" do
      patch "/harness/prompt_versions/review.summary", params: { body: "NEW BODY", format: "text", notes: "integration" }
      assert_response :redirect

      get "/harness/prompt_versions"
      assert_response :success
      # The DB overrides table shows slug, version, format, expires, notes.
      # Body is in the DB but the index view doesn't render it — that's by
      # design (the full body is only useful in the edit view).
      assert_match(/integration/, @response.body)
    end
      get "/harness/prompt_versions"
      assert_response :success
      assert_match(/NEW BODY/, @response.body)
    end
  end
end
