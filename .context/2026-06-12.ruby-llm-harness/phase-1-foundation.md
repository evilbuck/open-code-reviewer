---
status: completed
phase: 1
order: 1
plan: plan-manual-trigger-interface.md
phases_overview: plan-manual-trigger-interface-phases.md
difficulty: medium
model_hint: capable general model — bundler, AR migrations, validator authoring
buck_hint: /b-build
ralph_complexity: single
goal: "Boot the host app with Octokit wired from env, Repository table created, AR model testable; no UI yet."
files:
  - Gemfile
  - config/initializers/octokit.rb
  - db/migrate/20260613000001_create_repositories.rb
  - app/models/repository.rb
  - test/models/repository_test.rb
from_plan_steps: [1, 2]
depends_on: []
dependency_type: NONE
acceptance_criteria:
  - "[x] `bundle install` resolves with `gem \"octokit\", \"~> 9.0\"` added; `bundle show octokit` exits 0"
  - "[x] `config/initializers/octokit.rb` exists; defines `GITHUB_CLIENT` (memoized `Octokit::Client.new(access_token: ENV[\"GITHUB_TOKEN\"], api_endpoint: ENV[\"GITHUB_API_BASE\"])`); raises in production if `GITHUB_TOKEN` is missing; warns (does not raise) in dev/test"
  - "[x] `bin/rails db:migrate` creates `repositories` table with `owner`, `name`, `default_branch` (default \"main\"), `created_at`, `updated_at`, and a unique index on `[owner, name]`"
  - "[x] `Repository` model has presence validations on `owner` and `name`, `validates :owner, uniqueness: { scope: :name }`, `has_many :reviews` (deferred to Phase 2), scope `ordered` (alpha by owner then name), and `full_name` returning `\"#{owner}/#{name}\"`"
  - "[x] `test/models/repository_test.rb` passes — covers validations, uniqueness, ordered scope, full_name"
  - "[x] `bin/rails test test/models/repository_test.rb` exits 0; full host-app test suite (engine tests still green) passes"
  - "[x] `bin/rails runner \"puts Repository.ordered.map(&:full_name).inspect\"` works (empty array OK)"
  - "[x] No controller, view, route, job, or engine prompt file is touched in this phase"
completed_at: 2026-06-13
completed_by: buck-build
---

# Phase 1: Foundation

## User Goal

A non-engineer can hit `/pull_requests`, see open PRs across all configured
repos, click "Review" on any of them, and read the harness's structured
verdict on a dedicated review page (with a deep link to `/harness/runs/:id`
for the full step-level ledger). Phases are slices of that single outcome.

## Context

Phase 1 lays the substrate: the Octokit gem is installed and an initializer
exposes a memoized client, and the `Repository` table is in place with a
tested model. Nothing else depends on this phase, but everything later
depends on at least one of: the Octokit client (Phase 2+), the `Repository`
model (Phases 2-4), and the bundler-resolved `octokit` gem (everywhere).

**User goal (inherited):** manual one-click review of real GitHub PRs.

## Implementation Details

Two of the plan's 13 steps land in this phase:

1. **Plan step 1 — Gem + initializer.** Add `gem "octokit", "~> 9.0"` to
   the host `Gemfile`; run `bundle install`. Create
   `config/initializers/octokit.rb` that:
   - Defines a memoized `GITHUB_CLIENT = Octokit::Client.new(access_token: ENV["GITHUB_TOKEN"], api_endpoint: ENV["GITHUB_API_BASE"])` (or
     an instance-method wrapper — pick the style that survives
     reloads cleanly in `bin/rails runner`).
   - Validates `ENV["GITHUB_TOKEN"]` is present. In production (`Rails.env.production?`),
     raise with a clear message. In dev/test, log a warning and let the
     client fail lazily on first use.
   - The initializer does **not** make a network call.

2. **Plan step 2 — Repositories migration + model.**
   - Migration filename `db/migrate/20260613000001_create_repositories.rb`:
     `owner:string NOT NULL`, `name:string NOT NULL`, `default_branch:string NOT NULL DEFAULT 'main'`,
     `t.timestamps`, unique index on `[owner, name]`.
   - `app/models/repository.rb`:
     - `validates :owner, :name, presence: true`.
     - `validates :owner, uniqueness: { scope: :name }`.
     - `has_many :reviews` (forward declaration — `Review` model ships in
       Phase 2, but the association can be declared now; AR resolves it
       lazily at load time, so a missing constant is only a problem if
       a test instantiates the association. Skip the `has_many` line in
       this phase and add it in Phase 2 alongside the `Review` model to
       avoid a test-time NameError).
     - `scope :ordered, -> { order(:owner, :name) }`.
     - `def full_name; "#{owner}/#{name}"; end`.
   - `test/models/repository_test.rb` covers: presence validations,
     uniqueness scope, ordered scope on three inserted records,
     `full_name` returns the expected string.

**No `has_many :reviews` in this phase.** Add it in Phase 2 when the
`Review` model exists — keeps Phase 1 hermetic and avoids cross-phase
load-order hazards.

## Risks

- **Octokit version drift.** Pin `~> 9.0` to match Faraday already
  resolved by the harness. If `bundle install` produces a new Faraday
  version that breaks Ruby LLM, surface it before moving to Phase 2.
- **Initializer order vs. autoload.** Octokit 9.x autoloads — no
  `require "octokit"` needed in the initializer, but if the harness
  initializer loads first and sets `Octokit.config=...`, the host
  initializer must not clobber that. Use `Octokit.configure { |c| ... }`
  only for the api_endpoint, not for the access token.
- **Migration timestamp collision.** Confirm no other `db/migrate/*` files
  share the `20260613000001` prefix (e.g. a half-written previous run).
  If a file already exists, bump the timestamp and note it in the
  commit message.
- **`GITHUB_API_BASE` absence.** Octokit defaults to `https://api.github.com`
  if `api_endpoint` is nil — fine for production, but the test for the
  initializer should assert the client is constructible without it.

## Verification

```bash
# 1. Gem resolves
bundle show octokit

# 2. Initializer boots without raising in test (no GITHUB_TOKEN required)
bin/rails runner "puts defined?(GITHUB_CLIENT).inspect"   # => "constant"

# 3. Initializer raises in production with no token
RAILS_ENV=production bin/rails runner "GITHUB_CLIENT" 2>&1 | grep -i "GITHUB_TOKEN"

# 4. Migration runs
bin/rails db:migrate
sqlite3 storage/development.sqlite3 ".schema repositories"

# 5. Model tests pass
bin/rails test test/models/repository_test.rb

# 6. Full suite still green
bin/rails test
```

The engine's 27 tests must still pass — Phase 1 does not touch the engine
or any routes.

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
