# frozen_string_literal: true

require "test_helper"

class ReviewFlowTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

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
    @user = User.create!(github_id: 8000, github_login: "reviewflow", github_access_token: "gho_review")
    @repo = Repository.create!(user: @user, owner: "acme", name: "widget")
    OmniAuth.config.test_mode = true
    OmniAuth.config.allowed_request_methods = [:post]
    OmniAuth.config.silence_get_warning = true
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github", uid: "8000",
      info: { nickname: "reviewflow" },
      credentials: { token: "gho_review" }
    )
    post "/auth/github"
    while redirect?
      follow_redirect!
    end
    stub_github_client
    stub_harness_chat(
      summary_output: "Short summary",
      verdict_output: '{"summary":"Looks good","risk":"low","verdict":"approve","concerns":[]}'
    )
  end

  teardown do
    Harness::Workflow.reset!
    restore_harness_chat
    restore_github_client
    Harness::RunStep.delete_all
    Harness::Run.delete_all
    Review.delete_all
    Repository.delete_all
  end

  # ── workflow registration (same as TriggerReviewJobTest) ──────────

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

  # ── GithubClient stubs ────────────────────────────────────────────

  def stub_github_client(head_sha: "abc123", diff: "--- a/file.rb\n+++ b/file.rb\n@@ -1 +1 @@\n-old\n+new\n")
    @_orig_list = GithubClient.instance_method(:list_open_pull_requests)
    @_orig_pr    = GithubClient.instance_method(:pull_request)
    @_orig_diff  = GithubClient.instance_method(:pull_request_diff)

    pr_data = {
      number: 1,
      title: "Add foo",
      html_url: "https://github.com/acme/widget/pull/1",
      head_sha: head_sha,
      base_sha: "main"
    }

    GithubClient.define_method(:list_open_pull_requests) do |_repo|
      pr_struct = Struct.new(:number, :title, :html_url, :head_sha, :base_sha)
      [
        pr_struct.new(1, "Add foo", "https://github.com/acme/widget/pull/1", head_sha, "main"),
        pr_struct.new(2, "Fix bar", "https://github.com/acme/widget/pull/2", "def456", "main")
      ]
    end

    GithubClient.define_method(:pull_request) do |_repo, _num|
      Struct.new(:number, :title, :html_url, :head_sha, :base_sha).new(
        pr_data[:number], pr_data[:title], pr_data[:html_url],
        pr_data[:head_sha], pr_data[:base_sha]
      )
    end

    GithubClient.define_method(:pull_request_diff) { |_repo, _num| diff }
  end

  def restore_github_client
    if defined?(@_orig_list) && @_orig_list
      GithubClient.define_method(:list_open_pull_requests, @_orig_list)
      @_orig_list = nil
    end
    if defined?(@_orig_pr) && @_orig_pr
      GithubClient.define_method(:pull_request, @_orig_pr)
      @_orig_pr = nil
    end
    if defined?(@_orig_diff) && @_orig_diff
      GithubClient.define_method(:pull_request_diff, @_orig_diff)
      @_orig_diff = nil
    end
  end

  # ── Harness::Chat singleton stub ──────────────────────────────────

  def stub_harness_chat(summary_output:, verdict_output:)
    summary_response = Harness::Chat::Response.new(
      output: summary_output,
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

  def restore_harness_chat
    Harness::Chat.singleton_class.send(:remove_method, :new) if Harness::Chat.singleton_class.method_defined?(:new)
  rescue NameError
    # already removed
  end

  # ── helper ────────────────────────────────────────────────────────

  def review_post_params(overrides = {})
    { repository_id: @repo.id, pr_number: 1, pr_title: "Add foo",
      pr_url: "https://github.com/acme/widget/pull/1",
      head_sha: "abc123", base_sha: "main" }.merge(overrides)
  end

  # ── tests ─────────────────────────────────────────────────────────

  test "full flow index to harness run" do
    # 1. Index page shows both PRs with their Review forms
    get "/pull_requests"
    assert_response :success
    assert_select "form[action=\"/pull_requests\"]", count: 2

    # 2. Submitting a PR enqueues TriggerReviewJob and redirects
    assert_enqueued_with(job: TriggerReviewJob) do
      post "/pull_requests", params: { review: review_post_params }
    end
    assert_response :redirect
    follow_redirect!
    assert_response :success

    # 3. Review is pending before the job runs
    review = Review.last
    assert_equal "pending", review.status

    # 4. Running the job completes the review via the harness workflow
    perform_enqueued_jobs
    review.reload
    assert_equal "succeeded", review.status
    assert review.harness_run_id > 0
    assert_equal "Looks good", review.summary

    # 5. The review show page links to the harness run
    get "/reviews/#{review.id}"
    assert_response :success
    assert_match %r{/harness/runs/\d+}, response.body

    # 6. The harness run page is reachable
    get "/harness/runs/#{review.harness_run_id}"
    assert_response :success
  end

  test "stale head_sha fails the review" do
    # Re-stub GithubClient#pull_request to return a *different* head_sha
    restore_github_client
    stub_github_client(head_sha: "stale999")

    # POST succeeds — review is created pending
    assert_difference("Review.count", 1) do
      post "/pull_requests", params: { review: review_post_params }
    end
    assert_response :redirect

    review = Review.last
    assert_equal "pending", review.status

    # The job raises because head_sha doesn't match
    assert_raises(RuntimeError) do
      perform_enqueued_jobs
    end

    review.reload
    assert_equal "failed", review.status
    assert_match(/stale/i, review.error_message)
  end

  test "disconnect clears token and signs out" do
    # Verify signed in state
    get "/pull_requests"
    assert_response :success
    assert @user.reload.github_access_token.present?

    # Disconnect via DELETE /auth/github
    delete disconnect_github_path
    assert_redirected_to repositories_path
    assert_match(/Disconnected/i, flash[:notice])

    # Token should be cleared
    assert_nil @user.reload.github_access_token

    # Subsequent requests show unauthenticated state
    get "/repositories/connect"
    assert_redirected_to repositories_path
    assert_match(/connect to GitHub/i, flash[:alert].to_s)
  end
end
