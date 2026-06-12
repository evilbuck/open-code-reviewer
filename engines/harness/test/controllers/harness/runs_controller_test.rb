require "test_helper"

module Harness
  class RunsControllerTest < ActionDispatch::IntegrationTest
    setup do
      Harness::Run.create!(
        workflow_slug: "demo",
        status: "succeeded",
        input: { foo: "bar" },
        started_at: Time.current,
        finished_at: Time.current + 1.second
      )
    end

    test "GET /harness/runs returns 200" do
      get "/harness/runs"
      assert_response :success
    end

    test "GET /harness/runs.json returns the ledger" do
      get "/harness/runs.json"
      assert_response :success
      body = JSON.parse(@response.body)
      assert body.is_a?(Array)
      assert_equal "demo", body.first["workflow_slug"]
    end

    test "GET /harness/runs/:id shows one run" do
      run = Harness::Run.last
      get "/harness/runs/#{run.id}"
      assert_response :success
    end
  end
end
