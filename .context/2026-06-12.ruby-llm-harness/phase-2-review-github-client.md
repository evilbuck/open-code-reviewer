---
status: completed
phase: 2
order: 2
plan: plan-manual-trigger-interface.md
phases_overview: plan-manual-trigger-interface-phases.md
difficulty: medium
model_hint: capable general model — AR state machines + service seam design
buck_hint: /b-build
ralph_complexity: single
goal: "Persist review records with a tested state machine, and fetch PR data via a hermetically testable GithubClient."
files:
  - db/migrate/20260613000002_create_reviews.rb
  - app/models/review.rb
  - app/models/repository.rb
  - test/models/review_test.rb
  - app/services/github_client.rb
  - test/services/github_client_test.rb
from_plan_steps: [3, 4]
depends_on: [1]
dependency_type: HARD
acceptance_criteria:
  - "[x] Migration creates `reviews` table with `repository_id` (FK → repositories, indexed), `pr_number` (integer), `pr_title`, `pr_url`, `head_sha`, `base_sha`, `status` (string, default \"pending\"), `harness_run_id` (integer, nullable), `summary` (text), `error_message` (text), `started_at`, `finished_at`, timestamps; index on `[repository_id, pr_number, created_at]`"
  - "[x] `Repository` model now declares `has_many :reviews, dependent: :destroy`"
  - "[x] `Review` model: belongs_to :repository; presence + numericality validations; `status` whitelisted to `pending|running|succeeded|failed`; scopes `recent`, `running`, `succeeded`, `failed`; predicate methods `running?`, `succeeded?`, `failed?`; transition methods `mark_running!`, `mark_succeeded!`, `mark_failed!(error)` that set status, set `started_at`/`finished_at`, and persist"
  - "[x] `mark_running!` is idempotent / refuses if status is already terminal (succeeded|failed) — raises a domain error"
  - "[x] `GithubClient` is a plain Ruby class (no inheritance). `Octokit::Client` is constructed once per instance (memoized). Methods: `list_open_pull_requests(repository)`, `pull_request(repository, number)`, `pull_request_diff(repository, number)`, `ping(repository)`. Each returns the shape from the plan (OpenStruct with number/title/html_url/head_sha/base_sha for PR methods; String for diff)"
  - "[x] Octokit errors propagate from `GithubClient` to the caller — no rescue inside the client (controllers and the job handle the catch in later phases)"
  - "[x] `test/models/review_test.rb` covers: validations, status whitelist, scopes, transition methods, terminal-state guard on `mark_running!`"
  - "[x] `test/services/github_client_test.rb` covers each of the four methods by stubbing `Octokit::Client` at the class level (seam: the `Octokit::Client` constant inside the service's `client` method, or an injectable factory — pick one and use it consistently)"
  - "[x] `bin/rails test` exits 0 across host-app + engine"
  - "[x] No controller, view, route, job, or workflow definition file is touched in this phase"
completed_at: 2026-06-13
completed_by: buck-build
---

# Phase 2: Review Model + GithubClient

## User Goal

A non-engineer can hit `/pull_requests`, see open PRs across all configured
repos, click "Review" on any of them, and read the harness's structured
verdict on a dedicated review page (with a deep link to `/harness/runs/:id`
for the full step-level ledger). Phases are slices of that single outcome.

## Context

Phase 1 brought up the Octokit gem and the `Repository` table. Phase 2
adds the **persistence half** of the review surface (`Review` AR model
with a state machine) and the **API seam** (`GithubClient` wrapping
Octokit). Together these are the data shape that Phases 3 (job) and 4
(controllers) both consume. The `Review` state machine is the single
source of truth for review lifecycle from this phase onward — the job
and controllers must use `mark_running!` / `mark_succeeded!` /
`mark_failed!` rather than poking `status` directly.

**User goal (inherited):** manual one-click review of real GitHub PRs.

## Implementation Details

Two of the plan's 13 steps land in this phase:

3. **Plan step 3 — Reviews migration + model.**
   - `db/migrate/20260613000002_create_reviews.rb` per the schema in
     `acceptance_criteria` above. Add an index on
     `[repository_id, pr_number, created_at]` for the future
     "latest review for a PR" lookup. `harness_run_id` is an integer
     (not a `belongs_to`) — it crosses the engine boundary and a hard
     FK would require `harness_runs` to be reachable from the host
     migration order. The harness has `harness_runs.id` as a primary
     key; an integer column is the documented contract.
   - `app/models/review.rb`:
     - `belongs_to :repository`.
     - `validates :pr_number, presence: true, numericality: { only_integer: true, greater_than: 0 }`.
     - `validates :pr_url, :head_sha, presence: true`.
     - `validates :status, inclusion: { in: %w[pending running succeeded failed] }`.
     - `scope :recent, -> { order(created_at: :desc) }`.
     - `scope :running, -> { where(status: "running") }`.
     - `scope :succeeded, -> { where(status: "succeeded") }`.
     - `scope :failed, -> { where(status: "failed") }`.
     - `def duration_ms; started_at && finished_at ? ((finished_at - started_at) * 1000).to_i : nil; end`.
     - `def running?; status == "running"; end` (and same for `succeeded?`, `failed?`).
     - `def mark_running!`: guard `if succeeded? || failed?` — raise
       `Review::AlreadyTerminal` (a `StandardError` subclass declared
       on the model). Otherwise set `status: "running"`, `started_at:
       Time.current`, save.
     - `def mark_succeeded!`: set `status: "succeeded"`, `finished_at:
       Time.current`, save.
     - `def mark_failed!(error)`: set `status: "failed"`, `error_message:
       error.message.to_s.first(2000)`, `finished_at: Time.current`, save.
   - `app/models/repository.rb` — add `has_many :reviews, dependent: :destroy` (safe now that `Review` exists).

4. **Plan step 4 — GithubClient service.**
   - `app/services/github_client.rb`:
     ```ruby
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
     ```
   - Errors propagate: the service does not rescue `Octokit::Error`. The
     controller (Phase 4) and the job (Phase 3) wrap calls in their own
     rescue blocks.
   - The Octokit client is constructed lazily on first call. The Phase 1
     initializer's `GITHUB_CLIENT` constant is **not** used here — the
     service is a per-instance, per-test seam. (The initializer
     constant can be used by a future console helper, but the service
     takes its own `token:` to keep tests hermetic.)

5. **Tests.**
   - `test/models/review_test.rb` — fixtures or factory_bot-lite; the
     existing Rails 8 default is fixtures. Cover:
     - Presence and numericality on `pr_number`.
     - `status` inclusion rejects `"unknown"`.
     - Scopes: insert 4 reviews with varied statuses, assert
       `Review.running.size == 1` etc.
     - `mark_running!` raises `Review::AlreadyTerminal` when called
       twice; succeeds when called once on a `pending` record.
     - `mark_succeeded!` sets `finished_at`; `mark_failed!` captures
       `error.message` and truncates long messages.
   - `test/services/github_client_test.rb`:
     - Stub `Octokit::Client.new` to return a double.
     - For `list_open_pull_requests`: assert `double.pull_requests("o/r", state: "open")` was called once and the result is mapped to OpenStructs.
     - For `pull_request`: assert the result is decorated.
     - For `pull_request_diff`: assert it returns the raw diff string.
     - For `ping`: assert `double.repository` was called with the full name.
     - Stub seam: prefer `allow(Octokit::Client).to receive(:new).and_return(double)` rather than WebMock — the service is the contract, not the HTTP layer.

## Risks

- **`harness_run_id` as bare integer.** Cross-engine FK is intentionally
  avoided; this means a deleted harness run leaves a dangling integer
  reference on the host `Review`. The plan accepts this. Phase 4's
  `ReviewsController#show` should check `harness_run_id` before linking
  to `/harness/runs/:id` (graceful "run not found" if the engine reports
  404).
- **State machine guard granularity.** The plan says "re-raise if already
  terminal" for the job. The model-level guard is more conservative
  (raises for `succeeded|failed` only — a `pending → running` transition
  is allowed, and a `running → running` re-entrant call is also allowed
  for retry behavior). Tests must assert both the rejection and the
  re-entrancy case to lock the contract.
- **OpenStruct vs. Data.define.** OpenStruct is what the plan specifies.
  In Ruby 3.2+ `Data.define` is faster and frozen by default. Stick to
  OpenStruct in this phase (matches the plan verbatim) but flag it as a
  phase-1.5 cleanup candidate.
- **Octokit test doubles and frozen string literals.** Octokit
  `Repository#full_name` and `PullRequest#number` are read from real
  response structs in production. The test double returns plain hashes;
  the `decorate` method calls `pr.head.sha` — the double must provide
  a hash with `head: { sha: "..." }` shape. Document the contract in
  the test file's header comment.
- **`ENV["GITHUB_TOKEN"]` in tests.** The service's initializer reads
  `ENV["GITHUB_TOKEN"]` as the default. Tests should pass `token: "test"`
  explicitly to avoid reading from the developer's shell env.

## Verification

```bash
# 1. Migration runs cleanly
bin/rails db:migrate
sqlite3 storage/development.sqlite3 ".schema reviews"

# 2. New model test passes
bin/rails test test/models/review_test.rb

# 3. Service test passes
bin/rails test test/services/github_client_test.rb

# 4. Repository tests still pass (backfilled has_many)
bin/rails test test/models/repository_test.rb

# 5. Full suite still green
bin/rails test

# 6. Manual smoke (no token required)
bin/rails runner 'r = Review.new(pr_number: 1, pr_url: "x", head_sha: "y"); puts r.valid?; puts r.errors.full_messages'
# expect: false, ["Repository must exist", "Status is not included in the list"]
```

The engine's 27 tests still pass.

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
