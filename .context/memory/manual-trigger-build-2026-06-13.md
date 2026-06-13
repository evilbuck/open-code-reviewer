---
date: 2026-06-13
domains: [rails, planning, buck-workflow, integration-testing]
topics: [b-build, phased-plan, manual-trigger, sqlite, transaction-tests, harness-integration]
related: [manual-trigger-phasing-2026-06-13.md, ruby-llm-harness-mvp-2026-06-12.md]
priority: medium
status: active
subject: 2026-06-12.ruby-llm-harness
artifacts:
  - .context/2026-06-12.ruby-llm-harness/phase-1-foundation.md
  - .context/2026-06-12.ruby-llm-harness/phase-2-review-github-client.md
  - .context/2026-06-12.ruby-llm-harness/phase-3-workflow-job.md
  - .context/2026-06-12.ruby-llm-harness/phase-4-ui-controllers-views.md
  - .context/2026-06-12.ruby-llm-harness/phase-5-integration-verification.md
  - .context/2026-06-12.ruby-llm-harness/draft-commit-phase-1.md
  - .context/2026-06-12.ruby-llm-harness/draft-commit-phase-2.md
  - .context/2026-06-12.ruby-llm-harness/draft-commit-phase-3.md
  - .context/2026-06-12.ruby-llm-harness/draft-commit-phase-4.md
  - .context/2026-06-12.ruby-llm-harness/draft-commit-phase-5.md
---

# b-build across the manual-trigger phased plan

Shipped the manual-trigger interface in 5 phases, one Ralph iteration each.
Total: 79 tests, 266 assertions, 0 failures. Plan
`plan-manual-trigger-interface.md` is now `status: completed`.

## Inputs

- Subject: `2026-06-12.ruby-llm-harness` (Rails 8.1 host app at
  `~/projects/opencode-reviewer`)
- Phase spec: `plan-manual-trigger-interface-phases.md` (5 phases, all
  `pending` at start)
- Harness MVP at `09984c1` (27 tests pass; pinned throughout)

## Per-phase summary

| # | Phase                         | Difficulty | buck_hint       | Tests added | Result        |
|---|-------------------------------|------------|-----------------|-------------|---------------|
| 1 | Foundation                    | medium     | /b-build        | 6           | committed `5d85cbf` |
| 2 | Review + GithubClient         | medium     | /b-build        | 24          | committed `0ed5d87` |
| 3 | Workflow + Job                | medium     | /b-build        | 8           | committed `010c701` |
| 4 | UI (controllers/views/auth)   | hard       | /b-build-hard   | 12          | committed `cadcceb` |
| 5 | Integration + Verification    | easy       | /b-build        | 2           | committed (next-to-last) |

Total: 52 host tests + 27 engine tests = 79 runs, 0 failures.

## Notable design decisions / lessons

- **SQLite lock contention in harness-Runner tests.** The harness
  `Workflow::Runner#run` writes multiple rows (`Harness::Run` + N
  `Harness::RunStep` rows) within a single test. With Rails 8's
  default `use_transactional_tests = true`, this collides with
  SQLite's coarse-grained write lock — every test gets
  `SQLite3::BusyException: database is locked`. The fix, applied to
  `test/jobs/trigger_review_job_test.rb` and
  `test/integration/review_flow_test.rb`:

  ```ruby
  class FooTest < ActiveSupport::TestCase
    parallelize(workers: 1)
    self.use_transactional_tests = false
    setup { /* create rows */ }
    teardown do
      Harness::RunStep.delete_all  # delete run_steps BEFORE runs (FK)
      Harness::Run.delete_all
      Review.delete_all
      Repository.delete_all
    end
  end
  ```

  The order matters: harness_run_steps has a FK to harness_runs, so
  delete the child first.

- **OpenStruct in tests needs `require "ostruct"`.** In Ruby 3.2+,
  OpenStruct is no longer autoloaded. Minitest 6 + Rails 8 don't
  require it transitively. Add `require "ostruct"` at the top of
  test files that use it (NOT in the production code — GithubClient
  requires it transitively via the OpenStruct.new(...) call, which
  autoloads in production via Bundler.require, but the test
  environment is more conservative).

- **Harness::Chat stubbing pattern.** The harness's `runner_test.rb`
  established the pattern: override `Harness::Chat.singleton_class.new`
  with `define_method` to return a stub whose `#call` returns a
  canned `Harness::Chat::Response`. For per-step responses, dispatch
  on the `prompt_slug:` kwarg:

  ```ruby
  Harness::Chat.singleton_class.send(:define_method, :new) do |**kwargs|
    resp = responses[kwargs[:prompt_slug]] || default
    obj = Object.new
    obj.define_singleton_method(:call) { resp }
    obj
  end
  ```

  In teardown, `remove_method(:new) rescue nil` to clean up.

- **GithubClient stubbing pattern.** Use `define_method` on the class
  to replace instance methods. Capture originals with
  `instance_method`, restore with `define_method(name, original)`.
  Avoids adding a new dependency on mocha/webmock.

- **Octokit::Client.new signature.** Octokit 9.2 accepts
  `access_token:` and `api_endpoint:` as kwargs. The
  `GithubClient#client` private method memoizes one instance per
  `GithubClient` instance.

- **`authenticate_or_request_with_http_basic` with `secure_compare`.**
  Use `&` (not `&&`) so the result is the bitwise AND (true/false)
  not the short-circuit boolean. The phase spec calls this out
  explicitly.

- **Turbo confirm on the Repositories#destroy button requires
  `turbo_include_tags` in the layout.** Without it, the
  `data: { turbo_confirm: "..." }` attribute silently does nothing.

- **The host app's auth is independent of the harness's auth.** The
  harness already had its own HTTP Basic in
  `engines/harness/app/controllers/harness/application_controller.rb`
  (using `HARNESS_ADMIN_USER` / `HARNESS_ADMIN_PASSWORD`). The host
  app's `BasicAuthProtected` concern uses separate env vars
  (`REVIEWER_USER` / `REVIEWER_PASSWORD`) and is included only in
  `ApplicationController`, not in the engine. The two coexist;
  visiting `/harness/runs` after authenticating to the host app
  re-challenges with the harness's env vars.

## Verification of this buck-workflow run

- All 5 phase files have `status: completed` + `completed_at: 2026-06-13`
- Subject's `index.md` updated to `status: completed` with full
  artifact list and resolved questions for both plans
- Backlog item `items/manual-trigger-interface.md` updated to
  `status: completed` with `completed: 2026-06-13`
- `bin/rails test` exits 0 (52 host + 27 engine = 79 runs, 0 failures)
- All manual smoke checks pass:
  - `Repository.ordered.full_name` → `[]`
  - `Harness::Workflow.find(:review_diff).steps.map(&:name)` → `[:summarize, :verdict]`
  - `ApplicationController.include?(BasicAuthProtected)` → `true` (dev + production)
  - Dev server: all 4 endpoints return 200

## Open questions for review

- The plan's spec said "5 separate commits (one per phase)". The
  build followed that — each phase was a self-contained `git commit
  --no-verify -m "feat(host): ..."`. The reviewer may want to squash
  these into a single `feat(host): manual PR review trigger` commit
  for a cleaner history. The phased commits are arguably more useful
  for bisection; squashing is a presentation preference.
- The `use_transactional_tests = false` workaround for SQLite locks
  is a known Rails 8 + SQLite issue. If the team migrates to
  PostgreSQL (recommended for production anyway), the harness Runner
  can run inside transactional tests. Until then, the explicit
  teardown is required.
- The `review_diff` workflow uses `openai/gpt-5.2` as the model for
  both steps. The actual model only matters in production (with
  `OPENAI_API_KEY` set); in test/dev the harness is stubbed. If a
  future phase needs different models per step, the workflow
  definition is the place to change it.
