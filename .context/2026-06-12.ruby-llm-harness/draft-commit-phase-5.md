## Title

test(host): end-to-end integration test for manual PR review flow

## Body

Phase 5 of `.context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md`
(`.context/2026-06-12.ruby-llm-harness/phase-5-integration-verification.md`).

- New `test/integration/review_flow_test.rb`:
  `ActionDispatch::IntegrationTest` with `ActiveJob::TestHelper`. Two
  tests:
  1. `test "full flow index to harness run"`: drives the complete
     user-facing path end-to-end with no real network calls.
     - Stubs `GithubClient` (`list_open_pull_requests`, `pull_request`,
       `pull_request_diff`) and `Harness::Chat` (per-step
       `Harness::Chat::Response` with the JSON verdict for `:verdict`).
     - GET `/pull_requests` → 200 with both PRs.
     - POST `/pull_requests` with one PR's hidden fields → 302 to
       `/reviews`, `Review` row exists with `status: "pending"`,
       `TriggerReviewJob` enqueued.
     - `perform_enqueued_jobs` → `Review.status == "succeeded"`,
       `harness_run_id > 0`, `summary == "Looks good"`.
     - GET `/reviews/:id` → 200, body includes
       `/harness/runs/<harness_run_id>` link.
     - GET `/harness/runs/<harness_run_id>` → 200 (proves the
       harness endpoint is reachable from the host app).
  2. `test "stale head_sha fails the review"`: same flow but
     `GithubClient#pull_request` returns a different `head_sha`.
     Asserts the review is `failed` with `error_message` matching
     `/stale/i`.
  Uses `use_transactional_tests = false` + `delete_all` teardown to
  avoid SQLite lock contention with the harness Runner's multi-row
  writes (same pattern as `trigger_review_job_test.rb`).

Verification: host 52 runs / 190 assertions + engine 27 / 76 = 79
total, 0 failures. Manual smoke:
- `Repository.ordered.full_name` → `[]` (no repos in DB, expected)
- `Harness::Workflow.find(:review_diff).steps.map(&:name)` → `[:summarize, :verdict]`
- `ApplicationController.include?(BasicAuthProtected)` → `true`
- `RAILS_ENV=production` Rails runner with `BasicAuthProtected` → `true`
- Dev server: all 4 endpoints (`/pull_requests`, `/reviews`,
  `/repositories`, `/harness/runs`) return 200

Plan `plan-manual-trigger-interface.md` is now complete. All 13
implementation steps across 5 phases have shipped; the host app's
manual-trigger MVP is live.

Refs: .context/2026-06-12.ruby-llm-harness/{plan-manual-trigger-interface,phase-5-integration-verification}.md
