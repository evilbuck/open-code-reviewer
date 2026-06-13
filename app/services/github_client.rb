require "ostruct"

class GithubClient
  # Build a client for a User — uses the user's per-user token.
  # When called with a nil user, returns a client with the
  # env-fallback token (legacy behavior).
  def self.for_user(user)
    new(token: user&.github_access_token)
  end

  # Build a client for a Repository — uses the per-user token if
  # the repository has a user, otherwise falls back to
  # ENV["GITHUB_TOKEN"] for orphan rows (manual-trigger build
  # legacy data).
  def self.for_repository(repository)
    token = repository.user&.github_access_token || ENV["GITHUB_TOKEN"]
    new(token: token)
  end

  def initialize(token: ENV["GITHUB_TOKEN"], api_endpoint: ENV["GITHUB_API_BASE"])
    @token = token
    @api_endpoint = api_endpoint
  end

  def list_open_pull_requests(repository)
    client.pull_requests(repository.full_name, state: "open").map { |pr| decorate(pr) }
  end

  def pull_request(repository, number)
    decorate(client.pull_request(repository.full_name, number))
  end

  def pull_request_diff(repository, number)
    # Octokit returns the raw unified diff as a String when the
    # diff media type is requested. GET repos/:owner/:repo/pulls/:number.
    client.pull_request(repository.full_name, number, accept: "application/vnd.github.v3.diff")
  end

  def ping(repository)
    client.repository(repository.full_name)
  end

  private

  def client
    @client ||= Octokit::Client.new(access_token: @token, api_endpoint: @api_endpoint)
  end

  def decorate(pr)
    OpenStruct.new(
      number: pr.number,
      title: pr.title,
      html_url: pr.html_url,
      head_sha: pr.head.sha,
      base_sha: pr.base.sha
    )
  end
end
