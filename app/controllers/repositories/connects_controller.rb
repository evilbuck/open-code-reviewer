module Repositories
  class ConnectsController < ApplicationController
    before_action :require_github_identity!

    # Cap the GitHub repos list at a hard limit so the connect
    # page never fetches an unbounded number of pages. We page
    # GitHub manually (max PER_PAGE per request) and stop once we
    # hit the cap, rather than relying on Octokit's auto_paginate
    # which would walk every page.
    REPOS_LIMIT = 300
    REPOS_PER_PAGE = 100

    def index
      client = Octokit::Client.new(access_token: current_user.github_access_token)
      github_repos = safe_github_repos(client)
      connected_keys = current_user
                         .repositories
                         .pluck(:owner, :name)
                         .map { |o, n| [ o, n ] }
                         .to_set

      @repos = github_repos.map do |gr|
        {
          owner: gr.owner.login,
          name: gr.name,
          default_branch: gr.default_branch.presence || "main",
          connected: connected_keys.include?([ gr.owner.login, gr.name ])
        }
      end
      @capped = github_repos.size >= REPOS_LIMIT
    ensure
      @captured_token ||= client.access_token if client.respond_to?(:access_token)
    end

    def create
      repos_param = params[:repos]
      selected = repos_param.present? ? repos_param.values.select { |v| v["selected"] == "1" } : []
      newly_created = 0

      selected.each do |v|
        owner = v["owner"].to_s
        name  = v["name"].to_s
        next if owner.blank? || name.blank?

        attrs = {
          user_id: current_user.id,
          owner: owner,
          name: name,
          default_branch: v["default_branch"].presence || "main"
        }

        existed = Repository.where(
          user_id: current_user.id, owner: owner, name: name
        ).exists?
        Repository.create!(attrs)
        newly_created += 1 unless existed
      rescue ActiveRecord::RecordNotUnique
        # Lost a race with a concurrent POST for the same
        # (user_id, owner, name); the partial unique index caught it.
        # The repo is connected for this user; just don't count it as new.
      end

      flash[:notice] = "Connected #{newly_created} new " \
                       "#{'repository'.pluralize(newly_created)}."
      redirect_to repositories_path
    end

    private

    # Fetch up to REPOS_LIMIT of the user's repositories, paging
    # through GitHub REPOS_PER_PAGE at a time and stopping early
    # once the cap is reached. We drive pagination manually
    # (instead of Octokit's auto_paginate) so we never request
    # more pages than the cap requires.
    def safe_github_repos(client)
      collected = client.repositories(nil, per_page: REPOS_PER_PAGE)
      collected = collected.to_a
      while collected.size < REPOS_LIMIT &&
            client.last_response&.rels&.dig(:next)
        collected.concat(client.last_response.rels[:next].get.data.to_a)
      end
      collected.first(REPOS_LIMIT)
    rescue Octokit::Unauthorized
      flash.now[:alert] = "Your GitHub token was revoked or expired. " \
                          "Please sign in again."
      []
    rescue Octokit::Error => e
      flash.now[:alert] = "GitHub API error: #{e.message}"
      []
    ensure
      @captured_token ||= client.access_token if client.respond_to?(:access_token)
    end
  end
end
