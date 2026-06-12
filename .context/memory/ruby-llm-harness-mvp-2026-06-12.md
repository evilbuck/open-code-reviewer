---
date: 2026-06-12
domains: [rails-engine, ruby-llm, prompt-registry, workflow]
topics: [harness, opencode-reviewer, ruby_llm, prompt-registry, workflow-engine, run-ledger, observability]
related: []
priority: high
status: active
subject: 2026-06-12.ruby-llm-harness
artifacts:
  - .context/2026-06-12.ruby-llm-harness/brainstorm-ruby-llm-harness.md
  - .context/2026-06-12.ruby-llm-harness/plan-ruby-llm-harness.md
  - .context/2026-06-12.ruby-llm-harness/review-ruby-llm-harness.md
  - engines/harness/
---

# Ruby LLM Harness MVP — Session Memory

## What was delivered

A Rails-mountable engine at `engines/harness/` that wraps Ruby LLM 1.16 and
provides a governed surface for prompt + workflow management. Mounted at
`/harness`. The MVP is the backbone for the future `opencode-reviewer`
review pipeline.

## Components shipped

- **Engine skeleton** — gemspec, lib/harness.rb, lib/harness/engine.rb,
  Rakefile, bin/rails, app/controllers/harness/application_controller.rb,
  layout, routes, README. 39 files total.
- **Driver layer** — `Harness::Config` reads 5 providers from ENV
  (openai, xai, minimax, openrouter, zai-coding-plan). Custom base URLs for
  the OpenAI-compatible ones.
- **Prompt registry** — `Harness::Prompt::Loader` discovers
  `app/prompts/<category>/<slug>/v<n>.{md,md.erb,yml}` at boot. Highest
  version wins. `Harness::Prompt::Resolver` checks DB override first, then
  code, then raises `Harness::PromptNotFound`.
- **Workflow engine** — class-level DSL (`Harness::Workflow.define :slug do
  step :name, uses: "...", model: "...", with: ->(ctx) { ... } end`).
  `Harness::Workflow::Runner` runs sequentially and records
  `predecessor_ids` per step for phase 2 DAG support.
- **Run ledger** — `Harness::Run` + `Harness::RunStep` capture every
  invocation: prompt version, model, tokens, cost, latency, output,
  errors. Exposed via `Harness::RunsController` (JSON API + HTML).
- **Pricing** — `engines/harness/config/pricing.yml` (vendored) + 
  `Harness::Pricer` for `(model, prompt_tokens, completion_tokens) → USD`.
- **Admin UI** — minimal Hotwire views: `/harness/runs` (list + show) and
  `/harness/prompt_versions` (list + override editor). HTTP Basic Auth in
  production, bypass in dev/test.
- **Tests** — 27 tests, 76 assertions, 0 failures, 0 errors. Covers Pricer,
  Resolver, Loader, Runner, Chat, both controllers, and an
  extraction-seam test that asserts no host-app references.
- **Documentation** — `engines/harness/README.md` covers adding prompts,
  overriding prompts, adding workflows, running workflows, and config.

## Files Modified

- `Gemfile` (added `harness` path gem + `ruby_llm ~> 1.0`)
- `Gemfile.lock` (regenerated)
- `config/routes.rb` (mounted `Harness::Engine` at `/harness`)
- `db/schema.rb` (regenerated to include harness tables)
- `engines/harness/**` (39 new files)

## Decisions / Resolutions

1. **Ruby LLM 0.x → 1.x** — Plan assumed 0.x; latest is 1.16.0. Chat
   wrapper extracts tokens via `input_tokens` / `output_tokens` (the 1.x
   response API) and maps them to harness's `prompt_tokens` /
   `completion_tokens`. Cost helper available on the response in 1.15+ but
   we still use the harness's own Pricer for consistency across providers.

2. **Engine migrations** — Rails 8 doesn't auto-include engine migrations in
   the host's `db/migrate` path. Added a Railtie-style initializer in
   `engine.rb` that appends the engine's `db/migrate` to the host's
   `paths["db/migrate"]` (with a dedup guard). Verified working in dev +
   test.

3. **Route param `:slug`** — The default `resources` `:id` constraint
   doesn't allow dots, but prompt slugs are `category.slug` so dots are
   required. Used `resources ..., param: :slug, constraints: { slug:
   %r{[^/]+} }` in `engines/harness/config/routes.rb`.

4. **Test stubbing for Runner** — Stubbing `Harness::Chat` as a constant
   swap broke `Harness::Chat::Response` references inside the stub. Switched
   to overriding the singleton method `Harness::Chat.new` to return an
   anonymous object whose `#call` returns the canned response. Cleaner
   because the rest of `Harness::Chat` stays intact for tests that need it.

5. **Engine ApplicationController inheritance** — Plan said inherit from
   `::ApplicationController` (host's). Changed to inherit from
   `ActionController::Base` directly so the engine is gem-extractable (the
   host's `allow_browser` filter doesn't apply to the engine).

6. **Extraction seam** — `engines/harness/test/extraction_seam_test.rb`
   greps the engine for references to the host's constants
   (`OpencodeReviewer`, `::ApplicationController`). Passes.

7. **Admin auth** — HTTP Basic Auth in production, bypass in dev/test.
   Gated by `HARNESS_ADMIN_USER` + `HARNESS_ADMIN_PASSWORD` env vars.
   Blocked with 503 if those envs are missing in production.

## Verification

- `bin/rails db:migrate` runs cleanly (3 migrations: prompt_versions, runs,
  run_steps). Also re-ran with rollback+replay to confirm idempotency.
- `bin/rails test engines/harness/test/` — 27 runs, 76 assertions, 0
  failures, 0 errors, 0 skips.
- End-to-end smoke test: defined `:smoke` workflow with 2 steps, ran it,
  verified Run + 2 RunSteps with predecessor_ids, token counts (150 each),
  and cost ($0.00125 + $0.00105 = $0.00230).
- HTTP smoke test (Rack::Test with localhost): `GET /harness/runs` → 200,
  `GET /harness/prompt_versions` → 200, `GET /harness/runs.json` → 200.

## Abandoned Approaches

- **Constant swap for chat stub** — Tried `Harness.const_set(:Chat,
  FakeChat)` in tests. Failed because the FakeChat referenced
  `Harness::Chat::Response` which no longer existed after the swap.
  Replaced with singleton-method override on `Harness::Chat.new`.
- **`Rails::Engine` migration auto-include** — Hoped Rails 8 would
  auto-include engine migrations. It doesn't. Added explicit initializer.
- **Inheriting engine controllers from host's `::ApplicationController`** —
  Made the engine unportable. Switched to `ActionController::Base`.

## Open Questions / Future

- **DAG / parallel step execution** — Phase 2. Data model already records
  `predecessor_ids` so the runner can be extended without migration churn.
- **Tool / function calling** — Phase 2. Workflow::Step already has a
  `tools:` field; just needs a registry + runner support.
- **Run replay, prompt version diff, A/B traffic split** — Phase 1.5.
- **Standalone gem publication** — Future. Engine layout is already
  gem-friendly.
- **First consumer wiring** — The `opencode-reviewer` review pipeline
  should be ported to use the harness. Not part of this MVP.

## Recommended Next Step

`/b-commit` to checkpoint the work. The current state on disk is the
deliverable; the commit makes it recoverable.
