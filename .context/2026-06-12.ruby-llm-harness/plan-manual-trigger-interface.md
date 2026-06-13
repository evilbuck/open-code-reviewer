---
status: active
date: 2026-06-13
subject: 2026-06-12.ruby-llm-harness
topics: [rails-controller, github, octokit, solidqueue, manual-trigger, host-app, code-review]
research: []
iterations: []
spec: null
memory: []
follows: plan-ruby-llm-harness.md
---

## User Goal

A small team (1-3 engineers + 1 PM/QA) needs a one-click way to run a code
review on a real GitHub PR. Today, the harness exists but has no consumer
surface — to use it, someone has to drop into `bin/rails runner` and
hand-build a workflow invocation. After this lands, a non-engineer can hit
`/pull_requests`, see open PRs across all configured repos, click "Review"
on any of them, and read the harness's structured verdict on a dedicated
review page (with a deep link to `/harness/runs/:id` for the full step-level
ledger). It is the **manual trigger** that the future webhook
(`POST /reviews` from GitHub) will share most of its surface with.

## Goal

Add the host-app surface that consumes the harness:

1. A `PullRequestsController` (index + create) that lists open PRs across
   all configured `Repository` rows via Octokit, and on POST enqueues a
   `TriggerReviewJob`.
2. A `ReviewsController` (index + show) that lists past `Review` rows and
   shows each one's harness run.
3. A `RepositoriesController` (index, new, create, destroy) that lets an
   editor add/remove which `owner/name` pairs are surfaced.
4. A new `Review` AR model (with `harness_run_id` FK to `harness_runs`) that
   bridges the host-app surface to the harness ledger.
5. A new `Repository` AR model listing the configured `owner/name` pairs.
6. A `GithubClient` service that wraps Octokit (list PRs, fetch diff,
   fetch PR).
7. A `TriggerReviewJob` that fetches the diff, calls
   `Harness::Workflow.run(:review_diff, input: {...})`, and updates the
   `Review` row.
8. Define the `:review_diff` workflow in `config/initializers/workflows.rb`
   using the existing `review/summary` prompt + a new `review/code_review`
   prompt that asks for a structured JSON verdict.
9. HTTP Basic Auth on the new routes in production, bypass in dev/test
   (matching the harness pattern, separate env vars).

## Context used / assumptions

- **Prior plan**: `plan-ruby-llm-harness.md` shipped the harness engine
  (commit `09984c1`). 27 tests pass, 5 providers configured, run ledger in
  place. This plan builds the **first consumer** of that harness.
- **Session context**: `NEXT-STEP.md` lists this work as the next step
  ("the harness is the substrate; the first workflow that uses it is what
  makes it valuable"). The host app is currently empty (`app/models/`,
  `app/controllers/`, `app/jobs/`, `app/views/` only contain boilerplate).
- **User-confirmed design forks** (from clarification interview):

  | # | Fork                | Resolution                                                                 |
  |---|---------------------|----------------------------------------------------------------------------|
  | 1 | GitHub auth         | Single `GITHUB_TOKEN` env var (PAT). One token, all configured repos.      |
  | 2 | Review persistence  | `Review` AR model in the host app, with `harness_run_id` → `harness_runs.id`. |
  | 3 | Repo config         | `Repository` table listing `owner/name` pairs. Editor UI to add/remove.    |

- **Assumptions** (defaulted, listed for review):

  | #  | Question              | Default                                                                       |
  |----|-----------------------|-------------------------------------------------------------------------------|
  | 4  | GitHub library        | `octokit ~> 9.0` (the de-facto Ruby GitHub client)                           |
  | 5  | Diff transport        | Fetched on demand by the job (not at click time) — keeps `index` fast        |
  | 6  | Workflow shape        | 2 steps: `summarize` (existing prompt, prose) → `verdict` (new, JSON)         |
  | 7  | Background            | SolidQueue (already in `Gemfile`). `TriggerReviewJob` extends `ApplicationJob` |
  | 8  | Auth                  | HTTP Basic in prod via `REVIEWER_USER` / `REVIEWER_PASSWORD`; bypass in dev/test |
  | 9  | LLM model             | `openai/gpt-5.2` (already in `engines/harness/config/pricing.yml`)            |
  | 10 | Review state machine  | String column `status`: `pending` \| `running` \| `succeeded` \| `failed`     |
  | 11 | Multi-PR support      | One click = one `Review` row. No batching in MVP.                             |
  | 12 | Re-triggering         | Allowed — creates a new `Review` row (history preserved).                     |
  | 13 | PR data drift         | The job re-fetches the diff and uses the stored `head_sha` as source of truth |

## Scope

In scope:

- **Gem + config**: add `octokit`, `config/initializers/octokit.rb` (reads
  `GITHUB_TOKEN` + optional `GITHUB_API_BASE`).
- **Models + migrations** (host-app side):
  - `Repository` — `owner`, `name`, `default_branch`, timestamps.
  - `Review` — `repository_id`, `pr_number`, `pr_title`, `pr_url`,
    `head_sha`, `base_sha`, `status`, `harness_run_id`, `summary`,
    `error_message`, `started_at`, `finished_at`, timestamps.
- **Services**:
  - `GithubClient` — wraps Octokit: `list_open_pull_requests(repo)`,
    `pull_request(repo, number)`, `pull_request_diff(repo, number)`.
- **Workflow**:
  - Define `:review_diff` in `config/initializers/workflows.rb`
    (2 steps: `summarize`, `verdict`).
  - Add `engines/harness/app/prompts/review/code_review/v1.md.erb` — asks
    for JSON `{summary, risk, verdict, concerns[]}`.
- **Job**:
  - `TriggerReviewJob` — `perform(review_id)`: fetches diff + sha, calls
    `Harness::Workflow.find(:review_diff).run(input:)`, persists
    `harness_run_id` and the parsed `verdict` step's output on the
    `Review` row.
- **Controllers + views**:
  - `PullRequestsController#index` — list open PRs from all
    `Repository.ordered` rows (grouped by repo), each with a "Review"
    button (form to `POST /pull_requests`).
  - `PullRequestsController#create` — accept `repository_id` +
    `pr_number`, create a `Review` row in `pending`, enqueue
    `TriggerReviewJob.perform_later`, redirect to `reviews_path`.
  - `ReviewsController#index` — list `Review` rows, newest first, with
    status + summary preview.
  - `ReviewsController#show` — show review metadata, link to
    `/harness/runs/:id` for the step ledger.
  - `RepositoriesController` — `index` (list), `new`/`create` (add),
    `destroy` (remove).
- **Routes**: under host app, root → `pull_requests#index`.
- **Auth**: HTTP Basic in production, bypass in dev/test. Implemented as
  a `before_action` concern.
- **Tests** (host-app, Minitest):
  - `RepositoryTest`, `ReviewTest`
  - `GithubClientTest` (Octokit stubbed)
  - `TriggerReviewJobTest` (Octokit + harness stubbed)
  - `PullRequestsControllerTest`, `ReviewsControllerTest`,
    `RepositoriesControllerTest`
  - Integration: full click-through (index → create → job runs → show)

## Out of scope

- GitHub webhooks (the `pull_request` event handler) — the manual trigger
  is the foundation; the webhook can be added later by reusing
  `TriggerReviewJob`.
- OAuth per-user auth — global PAT for MVP.
- Per-repo tokens — single `GITHUB_TOKEN` for all configured repos.
- Commenting back on the PR (writing the verdict) — read-only in MVP.
- Pagination of the PR list — Octokit returns up to 100 by default.
- Caching the PR list to DB — fetched live each request.
- DAG / parallel workflows, tool calling, prompt replay, prompt diff —
  all already deferred to phase 1.5 / 2 of the harness.
- Token rotation UI — change `GITHUB_TOKEN` env var and restart.

## Affected files

**New (host-app models):**
- `app/models/repository.rb`
- `app/models/review.rb`

**New (host-app services + jobs):**
- `app/services/github_client.rb`
- `app/jobs/trigger_review_job.rb`

**New (host-app controllers):**
- `app/controllers/pull_requests_controller.rb`
- `app/controllers/reviews_controller.rb`
- `app/controllers/repositories_controller.rb`
- `app/controllers/concerns/basic_auth_protected.rb`

**New (host-app views):**
- `app/views/layouts/application.html.erb` (replace default, add nav)
- `app/views/pull_requests/index.html.erb`
- `app/views/reviews/index.html.erb`
- `app/views/reviews/show.html.erb`
- `app/views/repositories/index.html.erb`
- `app/views/repositories/new.html.erb`
- `app/views/repositories/_form.html.erb`

**New (host-app migrations):**
- `db/migrate/20260613000001_create_repositories.rb`
- `db/migrate/20260613000002_create_reviews.rb`

**New (host-app config):**
- `config/initializers/octokit.rb`
- `config/initializers/workflows.rb`

**New (host-app tests):**
- `test/models/repository_test.rb`
- `test/models/review_test.rb`
- `test/services/github_client_test.rb`
- `test/jobs/trigger_review_job_test.rb`
- `test/controllers/pull_requests_controller_test.rb`
- `test/controllers/reviews_controller_test.rb`
- `test/controllers/repositories_controller_test.rb`
- `test/integration/review_flow_test.rb`

**Modified (host-app):**
- `Gemfile` — add `gem "octokit", "~> 9.0"`
- `config/routes.rb` — add the three resources + root route
- `app/controllers/application_controller.rb` — include
  `BasicAuthProtected` concern
- `db/schema.rb` — regenerated

**New (engine prompt):**
- `engines/harness/app/prompts/review/code_review/v1.md.erb`

**Modified (engine):**
- None. The workflow is defined in the host app; the engine only gains a
  new prompt template.

**Removed:** none.

## Implementation steps

1. **Gem + initializer** — add `gem "octokit", "~> 9.0"` to `Gemfile`,
   `bundle install`, create `config/initializers/octokit.rb` that reads
   `GITHUB_TOKEN` (and optional `GITHUB_API_BASE` for GitHub Enterprise),
   exposes a memoized client. Validates the env var is present (raise in
   production, warn in dev). No UI yet.

2. **Repositories migration + model** —
   `db/migrate/20260613000001_create_repositories.rb` with `owner`, `name`,
   `default_branch` (default `"main"`), timestamps, unique index on
   `[owner, name]`. `app/models/repository.rb` with validations,
   `has_many :reviews`, scope `ordered` (alpha by `owner`, `name`),
   method `full_name` returning `"#{owner}/#{name}"`. Tests cover
   validations + scope.

3. **Reviews migration + model** —
   `db/migrate/20260613000002_create_reviews.rb` with `repository_id` (FK
   → repositories), `pr_number` (integer), `pr_title`, `pr_url`,
   `head_sha`, `base_sha`, `status` (string, default `"pending"`),
   `harness_run_id` (integer, nullable), `summary` (text), `error_message`
   (text), `started_at`, `finished_at`, timestamps. Index on
   `[repository_id, pr_number, created_at]`. `app/models/review.rb` with
   validations, `belongs_to :repository`, status whitelist, scopes
   `recent`, `running`, `succeeded`, `failed`, methods `duration_ms`,
   `running?`, `succeeded?`, `failed?`, `mark_running!`, `mark_succeeded!`,
   `mark_failed!(error)`. Tests cover state transitions + associations.

4. **GithubClient** — `app/services/github_client.rb`. Memoized
   `Octokit::Client`. Methods:
   - `list_open_pull_requests(repository)` — `client.pull_requests(repo.full_name, state: "open")`,
     returns an Array of OpenStruct with `number`, `title`, `html_url`,
     `head_sha` (= `head.sha`), `base_sha` (= `base.sha`).
   - `pull_request(repository, number)` — `client.pull_request(...)`,
     same shape.
   - `pull_request_diff(repository, number)` — `client.patch(...)`,
     returns a String of the unified diff.
   - `ping(repository)` — `client.repository(...)` for connectivity check
     (used in the Repositories form).

   Errors from Octokit bubble up; the controller catches them and renders
   a flash. Tests stub Octokit via the `GithubClient` seam (a class-level
   `Octokit::Client` double).

5. **Workflow definition + new prompt** —
   - Add `engines/harness/app/prompts/review/code_review/v1.md.erb`. Body:
     a prompt that asks the LLM to return a JSON code fence with
     `summary` (1-2 sentences), `risk` (`low|medium|high`), `verdict`
     (`approve|request_changes|comment`), `concerns` (array of
     `{file, line, message}`). Tells the model to respond with a single
     ```json ... ``` fence and nothing else.
   - `config/initializers/workflows.rb`:

     ```ruby
     Rails.application.config.after_initialize do
       Harness::Workflow.define :review_diff do
         step :summarize,
              uses: "review.summary",
              model: "openai/gpt-5.2"

         step :verdict,
              uses: "review.code_review",
              model: "openai/gpt-5.2",
              with: ->(ctx) { ctx.input.merge(summary: ctx[:summarize].output) }
       end
     end
     ```

6. **TriggerReviewJob** — `app/jobs/trigger_review_job.rb`:
   - `perform(review_id)`: load `Review`, call `mark_running!`, save
     `started_at`. Re-raise if already terminal.
   - Use `GithubClient.new` to fetch the PR (asserts `head_sha` matches
     the stored one — fail fast on stale trigger) and the diff.
   - Call
     `result = Harness::Workflow.find(:review_diff).run(input: { repo: repo.full_name, branch: base_ref, pr_number:, title:, diff: })`.
   - On success: parse the `verdict` step's output
     (`steps.find { |s| s.name == :verdict }.output`). Try
     `JSON.parse`; if the result starts with a `\`\`\`json` fence, strip
     it first. Persist `harness_run_id: result.run.id`, `summary` (the
     parsed JSON's `summary` or the raw string if not parseable),
     `mark_succeeded!`.
   - On error: `mark_failed!(e)`, set `error_message`, then re-raise so
     SolidQueue records the failure.
   - `retry_on Octokit::ServerError, wait: :polynomially_longer, attempts: 3`
     for transient network errors.

7. **BasicAuthProtected concern** —
   `app/controllers/concerns/basic_auth_protected.rb`. Mirrors the
   harness's auth: in production, require HTTP Basic via
   `REVIEWER_USER` / `REVIEWER_PASSWORD` env vars; bypass in dev/test.
   Returns 503 with a clear message if the env vars are missing in
   production.

8. **Controllers + views**:
   - `PullRequestsController#index`: load `Repository.ordered.includes(:reviews)`,
     for each call `GithubClient#list_open_pull_requests`, render grouped
     by repo. Each PR row is a form to `POST /pull_requests` with hidden
     `repository_id`, `pr_number`, `pr_title`, `pr_url`, `head_sha`,
     `base_sha`. Catches `Octokit::Error` and renders a flash.
   - `PullRequestsController#create`: build a new `Review` from the form
     params + `pr_title`/`pr_url` (the form carries them as hidden
     fields; we don't re-fetch the PR here to keep the create action
     fast and offline-friendly if GitHub is down), save with
     `status: "pending"`, enqueue `TriggerReviewJob.perform_later`,
     redirect to `reviews_path` with a flash.
   - `ReviewsController#index`: list `Review.recent.limit(50)`, columns:
     PR link, repo, status badge, started/finished, summary preview.
   - `ReviewsController#show`: review metadata + a "View harness run"
     link to `/harness/runs/<harness_run_id>` (if present).
   - `RepositoriesController`: standard CRUD. `new`/`create` form takes
     `owner/name/default_branch`. `destroy` shows a confirm via Turbo
     (or a plain confirm + POST).

9. **Routes + root** — `config/routes.rb`:

   ```ruby
   Rails.application.routes.draw do
     root "pull_requests#index"

     resources :pull_requests, only: [ :index, :create ]
     resources :reviews,       only: [ :index, :show ]
     resources :repositories

     mount Harness::Engine => "/harness"
   end
   ```

10. **Auth wiring** — `ApplicationController` includes
    `BasicAuthProtected`. For a one-operator internal tool, gating the
    whole host app is simpler than scoping it. The harness at `/harness`
    has its own auth (already in place); no conflict.

11. **Layout** — replace the default Rails 8 layout so `/pull_requests`,
    `/reviews`, `/repositories`, `/harness` are all reachable from a top
    nav. Minimal Hotwire; no JS required for MVP.

12. **Tests** — full Minitest coverage. Stub Octokit at the
    `GithubClient` level (or via WebMock on the HTTP layer; the seam is
    the `Octokit::Client` constant in `GithubClient`). Stub
    `Harness::Workflow.find(:review_diff).run` to return a canned
    `Result` struct in job tests.

13. **Verification** — see next section.

## Verification

- `bin/rails db:migrate` runs cleanly, creates the 2 host-app tables
  (`repositories`, `reviews`) without disturbing the harness tables.
- `bin/rails test` passes with 0 failures, 0 errors across host-app +
  engine tests. Engine's 27 tests still pass.
- `bin/rails runner "puts Repository.count"` returns the seed count (or 0).
- `bin/rails runner "GithubClient.new.list_open_pull_requests(Repository.first)"`
  returns a list (when `GITHUB_TOKEN` is set) or raises a clear error.
- `bin/rails runner "Harness::Workflow.find(:review_diff).run(input: {repo: 'r', branch: 'main', diff: '+ x'})"`
  (with `OPENAI_API_KEY` set) creates a Run + 2 RunSteps and returns the
  verdict.
- `curl localhost:3000/pull_requests` (with HTTP Basic if production)
  returns 200 with PR list HTML.
- `curl localhost:3000/reviews/:id` returns 200 with the verdict + link
  to the harness run.
- The integration test exercises the full flow (index → create → job
  runs → show) without any external network calls.

## Ralph Instructions

This is a **phased** plan. The work spans DB + UI + external API + auth +
7+ new files; running it all in one b-build pass risks scope drift and
will exhaust a single session. Run `/b-phase` after this plan to break
it into phases with dependencies and a resume protocol.

**Recommended phasing (preview):**

1. **Foundation** — gem + initializer, Repositories model + migration +
   tests. No UI, no external API calls yet.
2. **Review model + GithubClient + tests** — Review model + migration,
   `GithubClient` service with stubbed Octokit, model + service tests.
3. **Workflow + prompt + job** — define `:review_diff` workflow, add
   `code_review` prompt, `TriggerReviewJob` with stubbed harness, job
   tests.
4. **Controllers + views + routes + auth** — all three controllers,
   views, routes, basic auth concern, application layout, request specs.
5. **Integration + verification** — full integration test, manual smoke,
   end-to-end verification.

Treat each phase as one unit. Run `/b-build` → `/b-review` →
`/b-iterate` if needed → `/b-save` → `/b-commit` → `ralph_done` per
phase.

If the user prefers a single non-phased pass, drop the phasing here and
run `/b-build-hard` against this plan directly — but expect it to take a
full session.

## Risks

- **Octokit API rate limits + scope.** A PAT scoped to a single repo
  can't list PRs across orgs. The plan assumes the PAT has `repo` scope.
  Mitigation: `config/initializers/octokit.rb` checks `ENV["GITHUB_TOKEN"]`
  is set in production; the controller flashes a friendly error on
  `Octokit::Unauthorized` (401) and `Octokit::NotFound` (404).
- **Octokit dependency churn.** Octokit 9.x is stable but pulls Faraday.
  Faraday is already in `Gemfile.lock` (via Ruby LLM). Net: +1 direct
  gem, no transitive surprises.
- **JSON verdict parsing fragility.** The `verdict` step's output is
  supposed to be JSON, but the LLM may add prose around it. The job
  tries `JSON.parse` on the raw output, then strips `\`\`\`json` fences,
  then falls back to a flat string in `summary`. The harness's existing
  `truncate(result.output, 8192)` is already in place on the run_step.
- **Multi-repo token sharing.** The single `GITHUB_TOKEN` is used for
  every configured repo. If a future requirement is "different tokens
  for different orgs", the `Repository` model will need a `token` column.
  Deferred; not in scope.
- **Auth model duplication.** The host-app Basic Auth is a near-copy of
  the harness's. Could be extracted into a shared concern once the
  host-app grows. Deferred.
- **SolidQueue concurrency.** The default `JOB_CONCURRENCY=1` plus 3
  threads = 3 concurrent job runs. Each `Harness::Workflow.run` blocks
  one thread. If a user triggers 10 PRs at once, the queue catches up
  serially. Acceptable for MVP.
- **Re-triggering UX.** Re-clicking "Review" on the same PR creates a
  new `Review` row. Future: dedupe by `(repository_id, pr_number,
  head_sha)`. Deferred.
- **PR data drift.** A PR's title/head_sha could change between the
  index page and the create action. The job re-fetches the diff and
  uses the stored `head_sha` as the source of truth; a head_sha
  mismatch between the stored review and the live PR will be detected
  and surfaced as a `failed` review with a clear error message.

## Recommended next step

`/b-phase` to break this plan into the 5 phases above with a resume
protocol. Then `/b-build` against Phase 1. If the user prefers to run
it as a single non-phased build, skip `/b-phase` and run `/b-build-hard`
against this plan directly — but expect it to take a full session.
