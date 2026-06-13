## Title

feat(host): review_diff workflow + TriggerReviewJob

## Body

Phase 3 of `.context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md`
(`.context/2026-06-12.ruby-llm-harness/phase-3-workflow-job.md`).

- New `engines/harness/app/prompts/review/code_review/v1.md.erb`: ERB
  template instructing the model to return a single JSON object inside
  a `\`\`\`json` fence with `{summary, risk, verdict, concerns[]}`
- New `config/initializers/workflows.rb`: defines
  `Harness::Workflow.define :review_diff` with two steps —
  `:summarize` (existing `review.summary` prompt) → `:verdict` (new
  `review.code_review` prompt, `with:` lambda merges the summary into
  the input)
- New `app/jobs/trigger_review_job.rb`: extends `ApplicationJob`,
  `queue_as :default`, `retry_on Octokit::ServerError, wait:
  :polynomially_longer, attempts: 3`. `perform(review_id)`:
  1. Loads the `Review`, calls `mark_running!`
  2. Fetches the live PR via `GithubClient`; raises "stale head_sha:"
     if the stored SHA drifts
  3. Fetches the diff, calls
     `Harness::Workflow.find(:review_diff).run(input: {repo, branch,
     pr_number, title, diff})`
  4. Parses the verdict step's output (strips `\`\`\`json` fences, then
     `JSON.parse`); falls back to the raw string in `summary` on parse
     failure
  5. Persists `harness_run_id` + `summary`, calls `mark_succeeded!`
  6. Global `rescue => e` calls `mark_failed!(e)` if the review is
     not already failed, then re-raises so SolidQueue records the
     failure
- New `test/jobs/trigger_review_job_test.rb`: 8 runs covering happy
  path (raw JSON), fenced JSON, unparseable output, stale head_sha,
  harness workflow raise, already-succeeded, already-failed, and
  `retry_on Octokit::ServerError` registration. Uses
  `use_transactional_tests = false` + `delete_all` teardown to
  avoid SQLite lock contention with the harness's multi-row Runner

Test counts: host 38 + engine 27 = 65 runs, 187 assertions, 0 failures.
No controllers, views, routes, auth, or layout files touched.

Refs: .context/2026-06-12.ruby-llm-harness/{plan-manual-trigger-interface,phase-3-workflow-job}.md
