# frozen_string_literal: true

require "test_helper"

class ReviewTest < ActiveSupport::TestCase
  setup do
    @repo = Repository.create!(owner: "review-test-#{SecureRandom.hex(4)}", name: "widget")
  end

  # -- Validations ----------------------------------------------------------

  test "valid with required attributes" do
    review = Review.new(
      repository: @repo,
      pr_number: 42,
      pr_url: "https://github.com/acme/widget/pull/42",
      head_sha: "abc123",
      base_sha: "def456"
    )
    assert review.valid?
  end

  test "invalid without pr_number" do
    review = Review.new(
      repository: @repo,
      pr_url: "https://github.com/acme/widget/pull/42",
      head_sha: "abc123"
    )
    assert_not review.valid?
    assert_includes review.errors[:pr_number], "can't be blank"
  end

  test "invalid with non-positive pr_number" do
    review = Review.new(
      repository: @repo,
      pr_number: 0,
      pr_url: "https://github.com/acme/widget/pull/0",
      head_sha: "abc123"
    )
    assert_not review.valid?
    assert_includes review.errors[:pr_number], "must be greater than 0"
  end

  test "invalid with non-integer pr_number" do
    review = Review.new(
      repository: @repo,
      pr_number: 1.5,
      pr_url: "https://github.com/acme/widget/pull/1",
      head_sha: "abc123"
    )
    assert_not review.valid?
    assert_includes review.errors[:pr_number], "must be an integer"
  end

  test "invalid without pr_url" do
    review = Review.new(
      repository: @repo,
      pr_number: 1,
      head_sha: "abc123"
    )
    assert_not review.valid?
    assert_includes review.errors[:pr_url], "can't be blank"
  end

  test "invalid without head_sha" do
    review = Review.new(
      repository: @repo,
      pr_number: 1,
      pr_url: "https://example.com/pull/1"
    )
    assert_not review.valid?
    assert_includes review.errors[:head_sha], "can't be blank"
  end

  test "status rejects unknown values" do
    review = Review.new(
      repository: @repo,
      pr_number: 1,
      pr_url: "https://example.com/pull/1",
      head_sha: "abc123",
      status: "unknown"
    )
    assert_not review.valid?
    assert_includes review.errors[:status], "is not included in the list"
  end

  test "status accepts all valid states" do
    %w[pending running succeeded failed].each do |state|
      review = Review.create!(
        repository: @repo,
        pr_number: rand(1000..9999),
        pr_url: "https://example.com/pull/#{state}",
        head_sha: "sha_#{state}",
        status: state
      )
      assert review.valid?
      assert_equal state, review.status
    end
  end

  # -- Scopes ---------------------------------------------------------------

  test "scopes filter by status" do
    # Create reviews with varied statuses
    Review.create!(repository: @repo, pr_number: 1, pr_url: "u1",  head_sha: "s1", status: "pending")
    Review.create!(repository: @repo, pr_number: 2, pr_url: "u2",  head_sha: "s2", status: "running")
    Review.create!(repository: @repo, pr_number: 3, pr_url: "u3",  head_sha: "s3", status: "succeeded")
    Review.create!(repository: @repo, pr_number: 4, pr_url: "u4",  head_sha: "s4", status: "succeeded")
    Review.create!(repository: @repo, pr_number: 5, pr_url: "u5",  head_sha: "s5", status: "failed")

    assert_equal 1, Review.running.size
    assert_equal 2, Review.succeeded.size
    assert_equal 1, Review.failed.size
    assert_equal 5, Review.recent.size
    # recent scope: newest first
    assert_equal 5, Review.recent.first.pr_number
  end

  # -- Predicates -----------------------------------------------------------

  test "predicate methods reflect status" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s", status: "running")
    assert review.running?
    assert_not review.succeeded?
    assert_not review.failed?

    review.update!(status: "succeeded")
    assert_not review.running?
    assert review.succeeded?
    assert_not review.failed?
  end

  # -- State transitions ----------------------------------------------------

  test "mark_running! transitions pending to running" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s")
    assert_equal "pending", review.status

    review.mark_running!
    assert_equal "running", review.reload.status
    assert_not_nil review.started_at
  end

  test "mark_running! is re-entrant from running" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s", status: "running", started_at: Time.current)
    first_started_at = review.started_at

    review.mark_running!
    assert_equal "running", review.reload.status
    # started_at should be refreshed on each call
    assert review.started_at >= first_started_at
  end

  test "mark_running! raises AlreadyTerminal when succeeded" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s", status: "succeeded")

    assert_raises(Review::AlreadyTerminal) { review.mark_running! }
    assert_equal "succeeded", review.reload.status
  end

  test "mark_running! raises AlreadyTerminal when failed" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s", status: "failed")

    assert_raises(Review::AlreadyTerminal) { review.mark_running! }
    assert_equal "failed", review.reload.status
  end

  test "mark_succeeded! sets status and finished_at" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s", status: "running")
    assert_nil review.finished_at

    review.mark_succeeded!
    assert_equal "succeeded", review.reload.status
    assert_not_nil review.finished_at
  end

  test "mark_failed! captures error message and truncates" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s", status: "running")

    long_message = "x" * 3000
    error = StandardError.new(long_message)
    review.mark_failed!(error)

    assert_equal "failed", review.reload.status
    assert_not_nil review.finished_at
    assert review.error_message.length <= 2000
    assert_equal "x" * 2000, review.error_message
    assert review.error_message.start_with?("x" * 2000)
  end

  test "mark_failed! handles error with empty message" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s", status: "running")

    error = Class.new(StandardError) { def message; ""; end }.new
    review.mark_failed!(error)

    assert_equal "failed", review.reload.status
    assert_equal "", review.error_message
  end

  # -- duration_ms ----------------------------------------------------------

  test "duration_ms returns nil when not started" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s")
    assert_nil review.duration_ms
  end

  test "duration_ms returns nil when started but not finished" do
    review = Review.create!(repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s", started_at: Time.current)
    assert_nil review.duration_ms
  end

  test "duration_ms returns milliseconds when both timestamps set" do
    started  = Time.utc(2026, 6, 13, 12, 0, 0)
    finished = Time.utc(2026, 6, 13, 12, 0, 5)
    review = Review.create!(
      repository: @repo, pr_number: 1, pr_url: "u", head_sha: "s",
      started_at: started, finished_at: finished
    )
    assert_equal 5000, review.duration_ms
  end
end
