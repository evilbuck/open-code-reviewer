# frozen_string_literal: true

# Configure optional GitHub API base (e.g. GitHub Enterprise).
# Do this before constructing a client so every Octokit instance inherits
# the endpoint.  Harness may also set Octokit.configure, so only touch the
# keys we own.
Octokit.configure do |c|
  c.api_endpoint = ENV["GITHUB_API_BASE"] if ENV["GITHUB_API_BASE"].present?
end

# Lazily-constructed, shared Octokit client.
# Production MUST have GITHUB_TOKEN; dev/test warn but defer the failure.
GITHUB_CLIENT = begin
  unless ENV["GITHUB_TOKEN"].present?
    if Rails.env.production?
      raise "GITHUB_TOKEN environment variable is required in production. " \
            "Set it to a GitHub personal access token with repo and pull-request scopes."
    else
      Rails.logger.warn "GITHUB_TOKEN is not set — Octokit client will be unavailable."
    end
  end

  Octokit::Client.new(access_token: ENV["GITHUB_TOKEN"])
end
