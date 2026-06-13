---
status: completed
phase: 5
order: 5
plan: plan-manual-trigger-interface.md
phases_overview: plan-manual-trigger-interface-phases.md
difficulty: easy
model_hint: small/fast model — integration test scaffolding + smoke verification
buck_hint: /b-build
ralph_complexity: single
goal: "A full integration test exercises index → create → job runs → show with no real network calls; the manual smoke checklist passes end-to-end."
files:
  - test/integration/review_flow_test.rb
from_plan_steps: [12, 13]
depends_on: [4]
dependency_type: HARD
acceptance_criteria:
  - "[x] `test/integration/review_flow_test.rb` is a Rails integration test (or ActionDispatch::IntegrationTest) that performs the full flow without any external network calls"
  - "[x] Test sets up: 1 `Repository` row, stubs `GithubClient` so `list_open_pull_requests` returns 2 PRs and `pull_request` + `pull_request_diff` return canned data, stubs `Harness::Workflow.find(:review_diff).run` to return a canned `Result` with 2 steps and a JSON verdict"
  - "[x] Test steps: GET `/pull_requests` → 200, page shows both PRs; POST `/pull_requests` with one PR's hidden fields → 302 to `/reviews`, a `Review` row exists with `status: \"pending\"`, `TriggerReviewJob` was enqueued; `perform_enqueued_jobs` (or `perform_now` after re-fetching the job class) → `Review.status == \"succeeded\"`, `harness_run_id` set, `summary` matches the JSON; GET `/reviews` → 200, page lists the review; GET `/reviews/:id` → 200, page shows harness run link; GET `/harness/runs/<harness_run_id>` (or the JSON endpoint) → 200, the response contains the run's step data"
  - "[x] Negative path: PR's stored `head_sha` differs from the live `head_sha` returned by the stubbed `GithubClient#pull_request` → `Review.status == \"failed\"`, `error_message` mentions \"stale\", the failure is visible on the show page"
  - "[x] `bin/rails test test/integration/review_flow_test.rb` exits 0"
  - "[x] `bin/rails test` exits 0 across host-app + engine (target: ≥ 50 total tests)"
  - "[x] Manual smoke: in dev (`bin/rails server`), GET `/pull_requests` renders 200; with `GITHUB_TOKEN` unset, the page shows a flash about the missing token (no crash); with `REVIEWER_PASSWORD` set and `RAILS_ENV=production`, GET `/pull_requests` without basic auth returns 401, GET with the right `Authorization: Basic ...` header returns 200"
  - "[x] `bin/rails runner \"puts Repository.ordered.map(&:full_name).inspect\"` works (empty OK); `bin/rails runner \"Harness::Workflow.find(:review_diff).steps.map(&:name).inspect\"` returns `[:summarize, :verdict]`"
  - "[x] `curl -i http://localhost:3000/pull_requests` (dev) returns 200; `curl -i http://localhost:3000/reviews` returns 200; `curl -i http://localhost:3000/repositories` returns 200; `curl -i http://localhost:3000/harness/runs` returns 200 (or 401 if harness auth is enabled in dev)"
completed_at: 2026-06-13
completed_by: buck-build
---

# Phase 5: Integration + Verification

## User Goal

A non-engineer can hit `/pull_requests`, see open PRs across all configured
repos, click "Review" on any of them, and read the harness's structured
verdict on a dedicated review page (with a deep link to `/harness/runs/:id`
for the full step-level ledger). Phases are slices of that single outcome.

## Context

Phases 1-4 produced a working but unproven end-to-end flow. Phase 5 is
the proof: one integration test that exercises the entire path
(index → create → job → show → harness link) without any real network
calls, plus a manual smoke checklist that runs in dev. After this
phase, the manual-trigger MVP is complete.

**User goal (inherited):** manual one-click review of real GitHub PRs.

## Implementation Details

Two of the plan's 13 steps land in this phase:

12. **Plan step 12 — Integration test.**
    - `test/integration/review_flow_test.rb` is a single
      `ActionDispatch::IntegrationTest` that covers the full flow.
    - Stubs:
      - `GithubClient.new.list_open_pull_requests(repository)` →
        two PRs (PR #1, PR #2) with distinct titles, html_urls,
        and head_shas.
      - `GithubClient.new.pull_request(repository, 1)` →
        matches PR #1's head_sha, returns a structured OpenStruct.
      - `GithubClient.new.pull_request_diff(repository, 1)` →
        returns a fixed diff string.
      - `Harness::Workflow.find(:review_diff).run(input:)` → returns
        a `Result` with `run: Harness::Run.new(id: 999)` (just for
        the harness_run_id; the test does not write this to the
        harness DB) and `steps: [
          Harness::Workflow::Step.new(name: :summarize, output: "Short summary"),
          Harness::Workflow::Step.new(name: :verdict, output: '{"summary":"Looks good","risk":"low","verdict":"approve","concerns":[]}')
        ]`.
    - The stub strategy: use `allow_any_instance_of(GithubClient).to receive(...)`
      is fragile; prefer a class-level stub on `Octokit::Client` (the
      seam Phase 2 established) and let `GithubClient` be
      constructed normally. The harness stub goes on
      `Harness::Workflow.find` — that returns a `Workflow` instance
      whose `.run` is then stubbed.
    - Use `ActiveJob::TestHelper` (`include
      ActiveJob::TestHelper`) to control job execution. The test
      pattern:
      ```ruby
      class ReviewFlowTest < ActionDispatch::IntegrationTest
        include ActiveJob::TestHelper

        setup do
          @repo = Repository.create!(owner: "acme", name: "widget")
          # stubs ...
        end

        test "full flow index to harness run" do
          get "/pull_requests"
          assert_response :success
          assert_select "form[action=?]", "/pull_requests", count: 2

          assert_enqueued_with(job: TriggerReviewJob) do
            post "/pull_requests", params: {
              repository_id: @repo.id,
              pr_number: 1,
              pr_title: "Add foo",
              pr_url: "https://github.com/acme/widget/pull/1",
              head_sha: "abc123",
              base_sha: "main"
            }
          end
          assert_response :redirect
          follow_redirect!
          assert_response :success

          review = Review.last
          assert_equal "pending", review.status
          perform_enqueued_jobs
          review.reload
          assert_equal "succeeded", review.status
          assert_equal 999, review.harness_run_id
          assert_equal "Looks good", review.summary

          get "/reviews/#{review.id}"
          assert_response :success
          assert_match %r{/harness/runs/999}, response.body
        end

        test "stale head_sha fails the review" do
          # stub GithubClient#pull_request to return a different head_sha
          # ...
          perform_enqueued_jobs
          review.reload
          assert_equal "failed", review.status
          assert_match(/stale/, review.error_message)
        end
      end
      ```

13. **Plan step 13 — Verification.**
    - Run the full suite, then the manual smoke. The smoke
      commands are in the `Verification` section below; document
      their output in the session memory file
      (`.context/memory/manual-trigger-integration-2026-06-13.md`)
      when complete.

## Risks

- **Harness Run stub vs. real Run.** The integration test stubs
  `Harness::Workflow.find(:review_diff).run` to return a
  `Result` with a `Harness::Run.new(id: 999)`. This is *not* a
  persisted record. The `Review#harness_run_id` will be `999`,
  but visiting `/harness/runs/999` will 404 because the harness
  DB has no such row. Two options:
  1. Stub the harness's runs controller action too. Brittle.
  2. Insert a real `Harness::Run` record (with
     `Harness::Run.create!`) before the test runs, so the harness
     endpoint finds it. This is the recommended approach.
  - The acceptance criteria for this phase says the response
    "contains the run's step data" — to satisfy that, the test
    must create a real harness run with `run_steps` rows. That
    couples the integration test to the harness schema. Phase 5
    should be willing to read the harness's
    `Harness::Run` factory in `engines/harness/test/` to build
    the fixture.
- **Stubbing `Harness::Workflow.find` from outside the engine.**
  Use `allow(Harness::Workflow).to receive(:find).with(:review_diff)
  .and_return(workflow_double)` from the host-app test. This works
  because the engine's classes are loaded into the host app's
  process. No engine-specific test setup required.
- **Integration test isolation.** The test creates a
  `Repository` row but does not wrap in a transaction (Rails
  integration tests don't, by default — they use the
  `use_transactional_tests` setting). Use the
  `Capybara`/`database_cleaner`-style cleanup if the host app
  has it. For MVP, follow the convention set by the harness's
  existing integration test
  (`engines/harness/test/integration/harness/admin_flow_test.rb`).
- **ActionDispatch integration test parallelization.** Rails 8
  parallelizes tests by default. Stubs set in one test do not
  bleed into another if `setup` clears them — use `teardown do;
  Rails.application.reload_routes! end` only if route changes
  were involved (they weren't in this phase).
- **Manual smoke dependencies.** The dev server smoke requires
  `bin/rails server` to start, which holds the terminal. Use
  `curl` against a started server, or use `bin/rails runner` to
  drive the same paths headless. The acceptance criteria lists
  `curl` commands; the implementer can substitute `bin/rails
  runner` snippets if a dev server isn't convenient.

## Verification

```bash
# 1. Integration test
bin/rails test test/integration/review_flow_test.rb

# 2. Full suite
bin/rails test
# expect: 0 failures, 0 errors, ≥ 50 tests

# 3. Manual smoke
bin/rails runner "puts Repository.ordered.map(&:full_name).inspect"
bin/rails runner "puts Harness::Workflow.find(:review_diff).steps.map(&:name).inspect"

# 4. Dev server smoke
bin/rails server -d
curl -sS -o /dev/null -w "%{http_code}\n" http://localhost:3000/pull_requests
# expect: 200
curl -sS -o /dev/null -w "%{http_code}\n" http://localhost:3000/reviews
# expect: 200
curl -sS -o /dev/null -w "%{http_code}\n" http://localhost:3000/repositories
# expect: 200
curl -sS -o /dev/null -w "%{http_code}\n" http://localhost:3000/harness/runs
# expect: 200 (or 401 if harness dev auth is wired)
bin/rails stop  # or kill the daemon

# 5. Production-mode auth smoke
RAILS_ENV=production bin/rails runner "puts ApplicationController.include?(BasicAuthProtected)"
# expect: true
```

When all five checks pass, update the subject `index.md` to mark the
plan `status: completed` and write a session memory file recording
the integration test count and the smoke results.

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state. The subject's `index.md` should be updated to `status: completed` for `plan-manual-trigger-interface.md`.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
