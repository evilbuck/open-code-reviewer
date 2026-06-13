class TriggerReviewJob < ApplicationJob
  queue_as :default

  retry_on Octokit::ServerError, wait: :polynomially_longer, attempts: 3

  def perform(review_id)
    review = Review.find(review_id)
    review.mark_running!
    repo = review.repository

    client = GithubClient.for_repository(repo)
    pr = client.pull_request(repo, review.pr_number)
    if pr.head_sha != review.head_sha
      raise "stale head_sha: stored=#{review.head_sha} live=#{pr.head_sha}"
    end

    diff = client.pull_request_diff(repo, review.pr_number)
    result = Harness::Workflow.find(:review_diff).run(
      input: {
        repo: repo.full_name,
        branch: pr.base_sha,
        pr_number: review.pr_number,
        title: review.pr_title,
        diff: diff
      }
    )

    verdict_step = result.steps.find { |s| s.name == :verdict }
    parsed = parse_verdict(verdict_step.output)

    review.update!(
      harness_run_id: result.run.id,
      summary: parsed.is_a?(Hash) ? (parsed["summary"] || verdict_step.output.to_s) : verdict_step.output.to_s
    )
    review.mark_succeeded!
  rescue => e
    if review&.persisted? && !review.failed?
      review.mark_failed!(e)
    end
    raise
  end

  private

  def parse_verdict(raw)
    text = raw.to_s.strip
    if text.start_with?("```")
      text = text.sub(/\A```json\s*/i, "").sub(/```\s*\z/i, "").strip
    end
    JSON.parse(text)
  rescue JSON::ParserError
    nil
  end
end
