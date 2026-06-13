# frozen_string_literal: true

# Contract for Octokit test doubles used in this file:
#   - pull_requests(repo, state:) returns Array of Hash-like objects with keys:
#     number, title, html_url, head: { sha: "..." }, base: { sha: "..." }
#   - pull_request(repo, number) returns a single such Hash
#   - patch(repo, number) returns a raw String diff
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
    methods.each do |name, value|
      obj.define_singleton_method(name) { |*| value }
    end
    obj
  end

  test "list_open_pull_requests returns decorated OpenStructs" do
    hashes = [pr_hash(number: 42, title: "Fix login bug",
                      html_url: "https://github.com/acme/widget/pull/42",
                      head_sha: "abc123", base_sha: "def456")]
    double = double_with(pull_requests: hashes)
    stub_octokit(double)
    client = GithubClient.new(token: "test")

    results = client.list_open_pull_requests(@repo)

    assert_equal 1, results.size
    pr = results.first
    assert_kind_of OpenStruct, pr
    assert_equal 42, pr.number
    assert_equal "Fix login bug", pr.title
    assert_equal "abc123", pr.head_sha
    assert_equal "def456", pr.base_sha
  end

  test "pull_request returns a single decorated OpenStruct" do
    double = double_with(
      pull_request: pr_hash(number: 99, title: "T", html_url: "u",
                            head_sha: "h", base_sha: "b")
    )
    stub_octokit(double)
    client = GithubClient.new(token: "test")

    pr = client.pull_request(@repo, 99)

    assert_kind_of OpenStruct, pr
    assert_equal 99, pr.number
    assert_equal "h", pr.head_sha
  end

  test "pull_request_diff returns raw diff string" do
    diff = "diff --git a/file.rb b/file.rb\n+new line"
    double = double_with(patch: diff)
    stub_octokit(double)
    client = GithubClient.new(token: "test")

    result = client.pull_request_diff(@repo, 42)

    assert_equal diff, result
  end

  test "ping calls repository on the client" do
    repo_info = OpenStruct.new(full_name: "acme/widget")
    double = double_with(repository: repo_info)
    stub_octokit(double)
    client = GithubClient.new(token: "test")

    result = client.ping(@repo)

    assert_equal "acme/widget", result.full_name
  end
end
