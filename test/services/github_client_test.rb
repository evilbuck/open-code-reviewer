# frozen_string_literal: true

# Contract for Octokit test doubles used in this file:
#   - pull_requests(repo, state:) returns Array of Hash-like objects with keys:
#   - pull_request(repo, number) returns a single such Hash
#   - pull_request(repo, number, accept: "...diff") returns the raw
#     String diff when the diff media type is requested
#   - repository(repo) returns any truthy value (content of ping response irrelevant)

require "test_helper"
require "ostruct"

class GithubClientTest < ActiveSupport::TestCase
  setup do
    @repo = Repository.create!(owner: "acme", name: "widget")
    @original_new = Octokit::Client.method(:new)
  end

  teardown do
    Octokit::Client.define_singleton_method(:new, @original_new) if @original_new
  end

  def stub_octokit(double)
    Octokit::Client.define_singleton_method(:new) { |*| double }
  end

  def pr_hash(number:, title:, html_url:, head_sha:, base_sha:)
    OpenStruct.new(
      number: number,
      title: title,
      html_url: html_url,
      head: OpenStruct.new(sha: head_sha),
      base: OpenStruct.new(sha: base_sha)
    )
  end

  def double_with(**methods)
    obj = Object.new
    methods.each { |name, value| obj.define_singleton_method(name) { |*_args| value } }
    obj
  end

  test "list_open_pull_requests returns decorated OpenStructs" do
    hashes = [pr_hash(number: 42, title: "Fix login bug",
                      html_url: "https://example.com/42",
                      head_sha: "abc", base_sha: "def")]
    client = GithubClient.new(token: "x")
    stub_octokit(double_with(pull_requests: hashes))

    prs = client.list_open_pull_requests(@repo)
    assert_equal 1, prs.size
    pr = prs.first
    assert_equal 42, pr.number
    assert_equal "Fix login bug", pr.title
    assert_equal "abc", pr.head_sha
    assert_equal "def", pr.base_sha
  end

  test "pull_request returns a single decorated OpenStruct" do
    hash = pr_hash(number: 1, title: "t", html_url: "u", head_sha: "h", base_sha: "b")
    client = GithubClient.new(token: "x")
    stub_octokit(double_with(pull_request: hash))

    pr = client.pull_request(@repo, 1)
    assert_equal 1, pr.number
    assert_equal "h", pr.head_sha
  end

  test "pull_request_diff returns raw diff string" do
    client = GithubClient.new(token: "x")
    # Octokit returns the diff when the diff accept-header is set;
    # the same pull_request method is used, just with a media type.
    stub_octokit(double_with(pull_request: "@@ -1 +1 @@
-old
+new
"))

    diff = client.pull_request_diff(@repo, 1)
    assert_includes diff, "-old"
    assert_includes diff, "+new"
  end

  test "ping calls repository on the client" do
    client = GithubClient.new(token: "x")
    stub_octokit(double_with(repository: { full_name: "acme/widget" }))

    assert client.ping(@repo)
  end

  test "for_user constructs a client with the user's token" do
    captured = nil
    stub = Object.new
    stub.define_singleton_method(:repositories) { |*_args| [] }
    stub.define_singleton_method(:pull_requests) { |*_args| [] }
    stub.define_singleton_method(:pull_request) { |*_args| nil }
    stub.define_singleton_method(:patch) { |*_args| "" }
    stub.define_singleton_method(:repository) { |*_args| { full_name: "x/y" } }
    Octokit::Client.define_singleton_method(:new) do |**opts|
      captured = opts[:access_token]
      stub
    end
    user = User.create!(github_id: 5000, github_login: "fgtok",
                        github_access_token: "gho_per_user_xyz")
    client = GithubClient.for_user(user)
    # Force lazy client creation so the stub is triggered.
    client.ping(@repo)
    assert_equal "gho_per_user_xyz", captured
  ensure
    user&.destroy!
  end

  test "for_repository for a user-owned repo uses the user's token" do
    user = User.create!(github_id: 5001, github_login: "fgrepouser",
                        github_access_token: "gho_per_user_repo")
    repo = Repository.create!(user: user, owner: "acme", name: "user-repo")
    captured = nil
    stub = Object.new
    stub.define_singleton_method(:repositories) { |*_args| [] }
    stub.define_singleton_method(:pull_requests) { |*_args| [] }
    stub.define_singleton_method(:pull_request) { |*_args| nil }
    stub.define_singleton_method(:patch) { |*_args| "" }
    stub.define_singleton_method(:repository) { |*_args| { full_name: "x/y" } }
    Octokit::Client.define_singleton_method(:new) do |**opts|
      captured = opts[:access_token]
      stub
    end
    client = GithubClient.for_repository(repo)
    # Force lazy client creation so the stub is triggered.
    client.ping(repo)
    assert_equal "gho_per_user_repo", captured
  ensure
    user&.destroy!
    repo&.destroy!
  end

  test "for_repository for an orphan repo falls back to ENV[GITHUB_TOKEN]" do
    ENV["GITHUB_TOKEN"] = "env_token_abc"
    orphan = Repository.create!(owner: "orphan-owner", name: "orphan-repo", user: nil)
    captured = nil
    stub = Object.new
    stub.define_singleton_method(:repositories) { |*_args| [] }
    stub.define_singleton_method(:pull_requests) { |*_args| [] }
    stub.define_singleton_method(:pull_request) { |*_args| nil }
    stub.define_singleton_method(:patch) { |*_args| "" }
    stub.define_singleton_method(:repository) { |*_args| { full_name: "x/y" } }
    Octokit::Client.define_singleton_method(:new) do |**opts|
      captured = opts[:access_token]
      stub
    end
    client = GithubClient.for_repository(orphan)
    # Force lazy client creation so the stub is triggered.
    client.ping(orphan)
    assert_equal "env_token_abc", captured
  ensure
    orphan&.destroy!
    ENV.delete("GITHUB_TOKEN")
  end
end
