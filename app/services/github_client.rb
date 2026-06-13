class GithubClient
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
    client.patch(repository.full_name, number)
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
