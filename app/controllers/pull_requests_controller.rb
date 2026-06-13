class PullRequestsController < ApplicationController
  rescue_from Octokit::Unauthorized, with: :handle_github_unauthorized
  rescue_from Octokit::NotFound,    with: :handle_github_not_found
  rescue_from Octokit::Error,       with: :handle_github_error

  def index
    repositories = current_user ? current_user.repositories.ordered.includes(:reviews) : Repository.none
    @repositories_with_prs = repositories.filter_map do |repo|
      prs = GithubClient.for_repository(repo).list_open_pull_requests(repo)
      [ repo, prs ] if prs.any?
    end
  end

  def create
    @review = Review.new(review_params.merge(status: "pending"))

    if @review.save
      TriggerReviewJob.perform_later(@review.id)
      flash[:notice] = "Review queued — you'll see it on the Reviews page in a moment."
      redirect_to reviews_path
    else
      flash.now[:alert] = @review.errors.full_messages.to_sentence
      repositories = current_user ? current_user.repositories.ordered.includes(:reviews) : Repository.none
      @repositories_with_prs = repositories.filter_map do |repo|
        prs = GithubClient.for_repository(repo).list_open_pull_requests(repo)
        [ repo, prs ] if prs.any?
      end
      render :index, status: :unprocessable_entity
    end
  end

  private

  def review_params
    params.require(:review).permit(:repository_id, :pr_number, :pr_title, :pr_url, :head_sha, :base_sha)
  end

  def handle_github_unauthorized(_exception)
    flash.now[:alert] = "GitHub authentication failed — check your GITHUB_TOKEN."
    @repositories_with_prs = []
    render :index, status: :ok
  end

  def handle_github_not_found(_exception)
    flash.now[:alert] = "One or more repositories were not found on GitHub — they may have been renamed or deleted."
    @repositories_with_prs = []
    render :index, status: :ok
  end

  def handle_github_error(exception)
    flash.now[:alert] = "GitHub API error: #{exception.message}"
    @repositories_with_prs = []
    render :index, status: :ok
  end
end
