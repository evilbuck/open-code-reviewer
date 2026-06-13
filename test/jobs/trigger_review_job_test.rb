# frozen_string_literal: true

require "test_helper"

class TriggerReviewJobTest < ActiveSupport::TestCase
  # SQLite can't handle concurrent test writes in parallel.
  parallelize(workers: 1)
  # The harness Runner writes multiple rows during a workflow run; nested
  # transactional tests + SQLite's coarse-grained locking collides. Use
  # truncation-based isolation for this class instead.
  self.use_transactional_tests = false

  setup do
    Harness::Prompt::Loader.discover!
    Harness::Workflow.reset!
    register_workflow!
    @repo = Repository.create!(owner: "acme", name: "widget")
    @review = Review.create!(
      repository: @repo,
      pr_number: 42,
      pr_title: "Fix widget rendering",
      pr_url: "https://github.com/acme/widget/pull/42",
      head_sha: "abc123"
    )
  end

  teardown do
    Harness::Workflow.reset!
    restore_chat
    restore_github_client
    Harness::RunStep.delete_all
    Harness::Run.delete_all
    Review.delete_all
    Repository.delete_all
  end

  def register_workflow!
    Harness::Workflow.define :review_diff do
      step :summarize,
           uses: "review.summary",
           model: "openai/gpt-5.2"

      step :verdict,
           uses: "review.code_review",
           model: "openai/gpt-5.2",
           with: ->(ctx) { ctx[:input].merge(summary: ctx[:summarize].output) }
    end
  end

  def stub_github_client(head_sha: "abc123", diff: "--- a/file.rb\n+++ b/file.rb\n@@ -1 +1 @@\n-old\n+new\n")
    @_orig_pull_request = GithubClient.instance_method(:pull_request)
    @_orig_pull_request_diff = GithubClient.instance_method(:pull_request_diff)
    pr_data = {
      number: @review.pr_number,
      title: @review.pr_title,
      html_url: @review.pr_url,
      head_sha: head_sha,
      base_sha: "base456"
    }
    GithubClient.define_method(:pull_request) do |_repo, _num|
      Struct.new(:number, :title, :html_url, :head_sha, :base_sha).new(
        pr_data[:number], pr_data[:title], pr_data[:html_url],
        pr_data[:head_sha], pr_data[:base_sha]
      )
    end
    GithubClient.define_method(:pull_request_diff) { |_repo, _num| diff }
  end

  def restore_github_client
    if defined?(@_orig_pull_request) && @_orig_pull_request
      GithubClient.define_method(:pull_request, @_orig_pull_request)
      @_orig_pull_request = nil
    end
    if defined?(@_orig_pull_request_diff) && @_orig_pull_request_diff
      GithubClient.define_method(:pull_request_diff, @_orig_pull_request_diff)
      @_orig_pull_request_diff = nil
    end
  end

  def stub_chat_per_step(verdict_output)
    summary_response = Harness::Chat::Response.new(
      output: "Short summary",
      usage: { prompt_tokens: 0, completion_tokens: 0, latency_ms: 1, cost_usd: 0.0 },
      error: nil,
      started_at: Time.current,
      finished_at: Time.current
    )
    verdict_response = Harness::Chat::Response.new(
      output: verdict_output,
      usage: { prompt_tokens: 0, completion_tokens: 0, latency_ms: 1, cost_usd: 0.0 },
      error: nil,
      started_at: Time.current,
      finished_at: Time.current
    )
    responses = { "review.summary" => summary_response, "review.code_review" => verdict_response }
    Harness::Chat.singleton_class.send(:define_method, :new) do |**kwargs|
      slug = kwargs[:prompt_slug]
      resp = responses[slug] || summary_response
      obj = Object.new
      obj.define_singleton_method(:call) { resp }
      obj
    end
  end

  def restore_chat
    Harness::Chat.singleton_class.send(:remove_method, :new) if Harness::Chat.singleton_class.method_defined?(:new)
  rescue NameError
    # already removed
  end

  test "happy path with raw JSON verdict" do
    stub_github_client
    stub_chat_per_step('{"summary":"Looks good","risk":"low","verdict":"approve","concerns":[]}')

    TriggerReviewJob.perform_now(@review.id)
    @review.reload

    assert_equal "succeeded", @review.status
    assert_kind_of Integer, @review.harness_run_id
    assert_operator @review.harness_run_id, :>, 0
    assert_equal "Looks good", @review.summary
    assert_not_nil @review.finished_at
  end

  test "fenced JSON verdict is parsed correctly" do
    stub_github_client
    fenced = "```json\n{\"summary\":\"Fenced summary\",\"risk\":\"medium\",\"verdict\":\"comment\",\"concerns\":[]}\n```"
    stub_chat_per_step(fenced)

    TriggerReviewJob.perform_now(@review.id)
    @review.reload

    assert_equal "succeeded", @review.status
    assert_equal "Fenced summary", @review.summary
  end

  test "unparseable output stores raw string in summary but still succeeds" do
    stub_github_client
    raw = "This is not JSON at all, just plain prose from the LLM"
    stub_chat_per_step(raw)

    TriggerReviewJob.perform_now(@review.id)
    @review.reload

    assert_equal "succeeded", @review.status
    assert_equal raw, @review.summary
  end

  test "stale head_sha fails the review" do
    stub_github_client(head_sha: "different_sha_999")
    stub_chat_per_step('{"summary":"x","risk":"low","verdict":"approve","concerns":[]}')

    assert_raises(RuntimeError) do
      TriggerReviewJob.perform_now(@review.id)
    end
    @review.reload
    assert_equal "failed", @review.status
    assert_match(/stale head_sha/, @review.error_message)
  end

  test "harness workflow raise fails the review and re-raises" do
    stub_github_client

    Harness::Workflow.define :review_diff do
      step :summarize, uses: "review.summary", model: "openai/gpt-5.2"
    end
    def @review.repository
      Repository.new(owner: "x", name: "y")
    end

    # Patch the workflow to raise on run
    wf = Harness::Workflow.find(:review_diff)
    def wf.run(**)
      raise "network down"
    end

    assert_raises(RuntimeError) do
      TriggerReviewJob.perform_now(@review.id)
    end
    @review.reload
    assert_equal "failed", @review.status
    assert_match(/network down/, @review.error_message)
  ensure
    Harness::Workflow.reset!
    register_workflow!
  end

  test "already-succeeded review raises AlreadyTerminal and is marked failed" do
    @review.update!(status: "succeeded", finished_at: Time.current)
    stub_github_client

    assert_raises(Review::AlreadyTerminal) do
      TriggerReviewJob.perform_now(@review.id)
    end
    @review.reload
    # The global rescue marks the already-succeeded review as failed
    # (since it's not yet failed).
    assert_equal "failed", @review.status
    assert_match(/already terminal/i, @review.error_message)
  end

  test "already-failed review does not overwrite error_message" do
    @review.update!(
      status: "failed",
      finished_at: Time.current,
      error_message: "original error"
    )
    stub_github_client

    assert_raises(Review::AlreadyTerminal) do
      TriggerReviewJob.perform_now(@review.id)
    end
    @review.reload
    assert_equal "failed", @review.status
    assert_equal "original error", @review.error_message
  end

  test "declares retry_on Octokit::ServerError" do
    handlers = TriggerReviewJob.rescue_handlers
    found = handlers.any? do |klass_or_array, _options|
      Array(klass_or_array).map(&:to_s).include?("Octokit::ServerError")
    end
    assert found, "Expected TriggerReviewJob to declare retry_on Octokit::ServerError"
  end
end
