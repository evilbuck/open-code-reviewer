# frozen_string_literal: true

require "test_helper"

class ReviewsControllerTest < ActionDispatch::IntegrationTest
  parallelize(workers: 1)
  self.use_transactional_tests = false

  setup do
    @repo = Repository.create!(owner: "acme", name: "widget")
  end

  teardown do
    Review.delete_all
    Repository.delete_all
  end

  test "index lists reviews newest first" do
    r1 = Review.create!(repository: @repo, pr_number: 1, pr_url: "https://example.com/1", head_sha: "abc", status: "succeeded", created_at: 1.day.ago)
    r2 = Review.create!(repository: @repo, pr_number: 2, pr_url: "https://example.com/2", head_sha: "def", status: "pending", created_at: 1.hour.ago)
    r3 = Review.create!(repository: @repo, pr_number: 3, pr_url: "https://example.com/3", head_sha: "ghi", status: "failed",  created_at: 5.minutes.ago)

    get reviews_path

    assert_response :ok
    # r3 (most recent) should appear before r2, which appears before r1
    body = response.body
    assert body.index("##{r3.pr_number}") < body.index("##{r2.pr_number}")
    assert body.index("##{r2.pr_number}") < body.index("##{r1.pr_number}")
  end

  test "show renders harness link when harness_run_id present" do
    review = Review.create!(repository: @repo, pr_number: 99, pr_url: "https://example.com/99", head_sha: "abc", status: "succeeded", harness_run_id: 42)

    get review_path(review)

    assert_response :ok
    assert_includes response.body, "/harness/runs/42"
    assert_includes response.body, "View full run"
  end

  test "show omits harness link when harness_run_id nil" do
    review = Review.create!(repository: @repo, pr_number: 88, pr_url: "https://example.com/88", head_sha: "abc", status: "pending", harness_run_id: nil)

    get review_path(review)

    assert_response :ok
    assert_not_includes response.body, "/harness/runs/"
  end
end
