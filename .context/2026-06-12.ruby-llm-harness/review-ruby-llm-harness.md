---
status: active
date: 2026-06-12
updated: 2026-06-12
subject: 2026-06-12.ruby-llm-harness
topics: [review, harness, rails-engine]
addresses: plan-ruby-llm-harness.md
completed: null
ralph_status: pending
from_review: b-review
---

# b-review: Ruby LLM Harness MVP

## Plan Source

- File: `.context/2026-06-12.ruby-llm-harness/plan-ruby-llm-harness.md`
- Goal: Ship a Rails-mountable engine that wraps Ruby LLM and provides prompt
  registry, workflow engine, run ledger, and minimal admin UI.
- Baseline: clean working tree on `master`; all changes in this commit.

## Evidence Sources

- Git status: 3 modified files (Gemfile, Gemfile.lock, config/routes.rb) + 1
  untracked dir (engines/) + generated db/schema.rb.
- 39 engine files created.
- 27 tests pass with 76 assertions, 0 failures, 0 errors, 0 skips.
- Migrations run cleanly: `bin/rails db:migrate` creates the three harness
  tables; `db:rollback STEP=10` + `db:migrate` re-runs them with no errors.
- End-to-end smoke test (Runner with a stubbed Chat) creates a Run + 2 RunSteps
  with correct predecessor_ids, token counts, and cost.
- HTTP smoke test via Rack::Test: GET /harness/runs → 200, GET
  /harness/prompt_versions → 200, GET /harness/runs.json → 200.

## Completion Matrix

| Plan Step                                          | Status        | Evidence                                                                                              |
|----------------------------------------------------|---------------|-------------------------------------------------------------------------------------------------------|
| 1. Scaffold the engine                             | complete      | engines/harness/{harness.gemspec, Gemfile, lib/harness/{version,engine}.rb, Rakefile, bin/rails, config/routes.rb, app/controllers/harness/application_controller.rb, app/views/layouts/harness/application.html.erb, README.md, .gitignore} all present. |
| 2. Register the engine in the host app             | complete      | Gemfile has `gem "harness", path: "engines/harness"` + `gem "ruby_llm", "~> 1.0"`. config/routes.rb mounts `Harness::Engine` at `/harness`. |
| 3. Engine config + provider initialization         | complete      | lib/harness/config.rb reads ENV for all 5 providers. lib/harness/pricer.rb loads config/pricing.yml. Verified: `Harness.config.providers.keys == [:openai, :xai, :minimax, :openrouter, :"zai-coding-plan"]`. |
| 4. Migrations + models                             | complete      | 3 migrations in engines/harness/db/migrate/. 3 models (PromptVersion, Run, RunStep) with validations, associations, scopes. Verified: tables created in dev + test DBs. |
| 5. Prompt::Loader + Prompt::Resolver               | complete      | Loader discovers `engines/harness/app/prompts/**/v*.{md,md.erb,yml}`. Resolver checks DB first, falls back to code, raises PromptNotFound. Verified: 5 pricer + 5 resolver + 3 loader tests pass. |
| 6. Workflow DSL + Runner                           | complete      | lib/harness/workflow.rb defines class-level DSL. lib/harness/workflow/runner.rb iterates steps, records predecessor_ids. Verified: 3 runner tests pass + smoke test in console. |
| 7. Harness::Chat                                   | complete      | lib/harness/chat.rb wraps RubyLLM.chat with token extraction, latency, cost. Verified: 2 chat tests pass. |
| 8. Admin controllers + views                       | complete      | RunsController (index/show, HTML + JSON), PromptVersionsController (index/edit/update). 4 views + 1 layout. Verified: 3 + 3 controller tests + 1 integration test pass. |
| 9. Tests                                           | complete      | 9 test files, 27 tests, 76 assertions. All pass. |
| 10. Verification                                   | complete      | db:migrate runs cleanly; bin/rails test passes; Rack::Test 200s on engine endpoints. |

## Plan Acceptance Criteria

- [x] `bin/rails db:migrate` runs cleanly and creates three tables
  (`harness_prompt_versions`, `harness_runs`, `harness_run_steps`) — verified.
- [x] `bin/rails test` passes with zero failures, zero errors — verified
  (27 tests, 76 assertions, 0 failures, 0 errors, 0 skips).
- [x] `bin/rails runner "puts Harness.config.providers.keys"` prints the five
  provider keys — verified: `[:openai, :xai, :minimax, :openrouter,
  :"zai-coding-plan"]`.
- [x] `bin/rails runner "Harness::Workflow.find(:smoke).run(input: ...)"`
  creates Run + RunStep rows and returns the response — verified via smoke
  test (with Ruby LLM stubbed).
- [x] `curl localhost:3000/harness/runs` returns 200 — verified via Rack::Test
  (host authorization blocks the default `example.org` host; localhost works).
- [x] Engine README documents the full path — `engines/harness/README.md`
  includes sections on adding prompts, overriding prompts, adding workflows,
  running workflows, and configuration.

## User Goal Analysis

- Goal (from plan): "A small team needs a single, governed surface to
  define, version, override, and execute LLM prompts and workflows across
  multiple providers."
- Met: The harness engine is mounted at `/harness`, the prompt registry
  (code + DB hybrid) works end-to-end, the workflow DSL + Runner execute
  steps with token/cost/latency capture, the run ledger persists to SQLite,
  and the admin UI lets a non-engineer override a prompt body in production
  without a deploy. All 5 provider slots in `Harness.config` are wired.
- Partial: The admin UI is HTML-only (no JSON / diff / replay) — that's
  intentional and matches the plan's phase 1.5 deferral.
- Missing: The first concrete consumer (`opencode-reviewer`'s review pipeline)
  hasn't been migrated to use the harness — that's a deliberate follow-up,
  not part of this MVP per the plan.
- Verdict: **met**.

## Risks (per plan)

- **Ruby LLM API drift** — Ruby LLM was on 0.x in the plan, now 1.x. Chat
  wrapper adapts: input_tokens/output_tokens are extracted by response
  method (preferred) or hash key. The wrapper is ~10 lines, change is
  local. Risk **mitigated**.
- **Provider config without keys** — Pricer + Resolver don't touch the
  network; the chat wrapper is the only network caller. Lazy
  `RubyLLM.configure` confirmed in test mode. Risk **mitigated**.
- **SQLite + Solid Queue + engine migrations** — Migrations auto-discovered
  via Railtie-style initializer in `engine.rb`. Verified working in dev +
  test envs. Risk **mitigated**.
- **Hotwire admin scope creep** — Admin is intentionally minimal (list +
  edit body + view ledger). Defer diff/replay/A-B. Risk **mitigated**.
- **Extraction seam drift** — extraction_seam_test.rb asserts no references
  to host's `OpencodeReviewer` constants. Passes. Risk **mitigated**.

## Out-of-scope changes

- `db/schema.rb` was regenerated by `db:migrate` to include the new tables.
  This is a normal side-effect, not an out-of-scope change.
- `Gemfile.lock` updated by `bundle install`. Normal.

## Issues Found

None blocking. One minor observation:

- The example prompt `engines/harness/app/prompts/review/summary/v1.md.erb`
  uses `<%= input[:repo] %>` etc. but tests that pass `input: { ... }` as a
  Hash get auto-converted to a JSON string by `format_input` in Chat. The
  Runner renders the prompt body with the original Hash via ERB binding, so
  the prompt body is rendered correctly. The chat call passes the JSON string
  as the user message. This is intentional but the README could mention it.
  Not blocking; captured for follow-up.

## Verdict

**Pass** — all plan acceptance criteria met, 0 failures across 27 tests,
end-to-end smoke test succeeds, engine is mounted and reachable, and
extraction-seam is clean.

## Recommended Next Step

`/b-save` to record the session memory + index update, then `/b-commit` to
checkpoint durable state.
