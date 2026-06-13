# frozen_string_literal: true

require "test_helper"
require "ostruct"

class PullRequestsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  parallelize(workers: 1)
  self.use_transactional_tests = false

  setup do
    @user = User.create!(github_id: 9000, github_login: "prtest", github_access_token: "gho_pr")
    @repo = Repository.create!(user: @user, owner: "acme", name: "widget")
    @repo2 = Repository.create!(user: @user, owner: "globex", name: "gadget")
    OmniAuth.config.test_mode = true
    OmniAuth.config.allowed_request_methods = [:post]
    OmniAuth.config.silence_get_warning = true
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github", uid: "9000",
      info: { nickname: "prtest" },
      credentials: { token: "gho_pr" }
    )
    post "/auth/github"
    while redirect?
      follow_redirect!
    end
  end

  teardown do
    Review.delete_all
    Repository.delete_all
    restore_list_open
  end

  def stub_github_prs(repo_prs_map)
    @_orig_list_open = GithubClient.instance_method(:list_open_pull_requests)
    GithubClient.define_method(:list_open_pull_requests) do |repo|
      repo_prs_map[repo.id] || []
    end
  end

  def restore_list_open
    if defined?(@_orig_list_open) && @_orig_list_open
      GithubClient.define_method(:list_open_pull_requests, @_orig_list_open)
      @_orig_list_open = nil
    end
  end

  def stub_github_error(error_class)
    @_orig_list_open = GithubClient.instance_method(:list_open_pull_requests)
    GithubClient.define_method(:list_open_pull_requests) do |_repo|
      raise error_class
    end
  end

  def pr_struct(number:, title:, html_url:, head_sha:, base_sha:)
    OpenStruct.new(number: number, title: title, html_url: html_url, head_sha: head_sha, base_sha: base_sha)
  end

  test "index renders 200 and groups PRs by repo" do
    pr1 = pr_struct(number: 42, title: "Fix bug", html_url: "https://github.com/acme/widget/pull/42", head_sha: "abc123", base_sha: "def456")
    pr2 = pr_struct(number: 7, title: "Add feature", html_url: "https://github.com/globex/gadget/pull/7", head_sha: "ghi789", base_sha: "jkl012")

    stub_github_prs(@repo.id => [pr1], @repo2.id => [pr2])

    get pull_requests_path

    assert_response :ok
    assert_select "form[action='#{pull_requests_path}'][method='post']", 2
    assert_select "td", /Fix bug/
    assert_select "td", /Add feature/
  end

  test "create with valid params creates a Review row and enqueues TriggerReviewJob" do
    stub_github_prs(@repo.id => [])

    assert_enqueued_jobs 0

    post pull_requests_path, params: {
      review: {
        repository_id: @repo.id,
        pr_number: "42",
        pr_title: "Fix the thing",
        pr_url: "https://github.com/acme/widget/pull/42",
        head_sha: "abc123def",
        base_sha: "base456"
      }
    }

    assert_redirected_to reviews_path
    assert_equal "Review queued — you'll see it on the Reviews page in a moment.", flash[:notice]

    review = Review.last
    assert_equal "pending", review.status
    assert_equal 42, review.pr_number
    assert_equal "Fix the thing", review.pr_title

    assert_enqueued_jobs 1
  end

  test "create with invalid params re-renders index with flash" do
    stub_github_prs(@repo.id => [])

    post pull_requests_path, params: {
      review: {
        repository_id: @repo.id,
        pr_number: "",
        pr_title: "Fix the thing",
        pr_url: "https://github.com/acme/widget/pull/42",
        head_sha: "abc123def",
        base_sha: "base456"
      }
    }

    assert_response :unprocessable_entity
    assert flash[:alert].present?
    assert_includes flash[:alert], "can't be blank"
  end

  test "Octokit::Error on index renders flash and 200" do
    stub_github_error(Octokit::Unauthorized)

    get pull_requests_path

    assert_response :ok
    assert flash[:alert].present?
    assert_includes flash[:alert].downcase, "unauthorized"
  end
end
