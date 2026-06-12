---
status: active
date: 2026-06-12
subject: 2026-06-12.ruby-llm-harness
topics: [rails-engine, ruby-llm, prompt-registry, workflow, observability, harness]
research: []
iterations: []
spec: null
memory: [ruby-llm-harness-mvp-2026-06-12.md]
---
## User Goal

A small team (1-3 engineers, 1 PM/QA) needs a single, governed surface to
**define, version, override, and execute LLM prompts and workflows** across
multiple providers. Today, adding a new prompt means a hand-rolled service
object with no observability, no versioning, and no override path. After
this lands, a developer can add a new review-style prompt and 3-step workflow
in one PR, a non-engineer can override a single prompt body in production
without redeploying, and every run is traceable end-to-end (model, cost,
latency, output). The harness is the backbone of the `opencode-reviewer`
product, and is designed to be extracted into a standalone gem later — but
that extraction is a future deliverable, not part of this MVP.

## Goal

Ship a Rails-mountable engine at `engines/harness/` that wraps [Ruby LLM](https://rubyllm.com/)
and provides:

1. **Driver layer** — configured once for all five providers (openai, xai,
   minimax, openrouter, zai-coding-plan) with custom `baseURL` for the
   OpenAI-compatible ones.
2. **Prompt registry** — code-first templates at
   `engines/harness/app/prompts/<slug>/v<n>.md.erb` (or `.yml` for
   structured prompts), DB mirror `harness_prompt_versions` for runtime
   overrides. Resolution: DB override (if present + not expired) → code
   version → 404.
3. **Workflow engine** — `Harness::Workflow` with a step DSL. Each step is
   `{ uses: "prompt.slug", with: {...}, model: "...", tools: [] }`. MVP runs
   steps sequentially; the data model records predecessor names so a DAG
   scheduler can drop in as phase 2 without migration churn.
4. **Run ledger** — `harness_runs` and `harness_run_steps` tables capture
   every invocation: prompt version, model, provider, tokens in/out, cost
   (from a vendored pricing YAML), latency, output (truncated), error class.
5. **JSON API** — `Harness::RunsController` exposing the ledger for
   inspection. A minimal Hotwire admin view lists prompts/versions/runs and
   lets an editor override a prompt body. Defer richer admin (diff/replay)
   to phase 1.5.

## Context used / assumptions

- **User-provided context:** brainstorm artifact
  `.context/2026-06-12.ruby-llm-harness/brainstorm-ruby-llm-harness.md`.
- **Session context:** current working directory is
  `~/projects/opencode-reviewer`, a fresh Rails 8.1.3 app on Ruby 4.0.0 with
  SQLite, Solid Queue/Cache/Cable, Hotwire, importmap, propshaft. No engines
  exist yet. AGENTS.md is empty.
- **Artifacts used:** brainstorm (above). No prior research or spec — the
  plan addresses the brainstorm's open questions inline as committed
  resolutions.
- **Assumptions / resolved open questions:**

  | # | Question | Resolution |
  |---|----------|------------|
  | 1 | Ruby LLM 1.x API surface + custom `baseURL` | Use `RubyLLM.chat(model:, provider:).with_instructions(...).ask`. OpenAI-compatible providers (minimax, zai, openrouter) configured with `c.openai_api_key` + `c.openai_api_base`. Standard `provider/model` strings throughout the harness. |
  | 2 | DAG execution model | Hand-roll in MVP. Linear `Harness::Workflow#run` iterates steps in declared order. Each step records `predecessor_ids` in metadata so phase 2 can add a topological scheduler without changing the run/step schema. |
  | 3 | Pricing data source | Vendor `engines/harness/config/pricing.yml`, frozen per release. A `Harness::Pricer` class computes USD cost from `(prompt_tokens, completion_tokens, model_id)`. Adding a model = adding a row, no code change. |
  | 4 | Admin UI scope for phase 1 | Ship a minimal Hotwire view: list prompts/versions + view-only run ledger + edit prompt body (writes a new `harness_prompt_versions` row). Defer diff/replay/A-B to phase 1.5. |
  | 5 | Tool/function calling in v1 | Defer. Use JSON-mode structured output (`with_schema` if available; otherwise a JSON-mode instruction) for the reviewer's v1. Add a `tools:` registry to the harness data model in phase 2. |
  | 6 | Auth on admin routes | HTTP Basic Auth in production via `RACK_ENV`-style env var (`HARNESS_ADMIN_USER` / `HARNESS_ADMIN_PASSWORD`). Bypass in dev/test. Admin routes mounted under `Harness::Engine` so they live entirely inside the engine. |
  | 7 | Extraction seam | Top-level `Harness::` module, engine name `harness`, all paths engine-relative. No cross-engine references in code. The `engines/harness/` directory is the future gem root. |

## Scope

In scope for this MVP:

- Engines folder scaffold (`engines/harness/`) with path-mounted
  registration in `config/application.rb` and the host `Gemfile`.
- `ruby_llm` gem added to `Gemfile` (path or rubygems) with a Rails
  initializer `config/initializers/harness.rb` that configures all five
  providers from ENV.
- Engine internals:
  - `Harness.config` — typed config object (provider keys, base URLs,
    pricing path, default model).
  - `Harness::Pricer` — token → USD lookup.
  - `Harness::Prompt::Resolver` — code + DB hybrid lookup.
  - `Harness::Prompt::Loader` — discovers code prompts at boot.
  - `Harness::Workflow` (DSL) + `Harness::Workflow::Runner`
    (sequential executor).
  - `Harness::Chat` — wraps `RubyLLM.chat`, captures tokens/cost/latency,
    records a `Harness::RunStep`.
  - ActiveRecord models: `Harness::PromptVersion`, `Harness::Run`,
    `Harness::RunStep`.
  - Migrations: three tables, namespaced under `harness_*`.
- Engine routes: `Harness::Engine` with `Harness::RunsController` (index +
  show) and `Harness::PromptVersionsController` (index + edit + update).
- JSON API responses for the run ledger.
- Minimal Hotwire views for the admin surface (one page per resource).
- Test coverage with Minitest (the default Rails 8 test framework):
  - Pricer
  - Prompt::Resolver (DB override, code default, missing slug)
  - Prompt::Loader (discovers from `app/prompts/`)
  - Workflow::Runner (linear execution, predecessor metadata recorded)
  - Chat (mocked RubyLLM, asserts a RunStep row is created with the right
    fields)
  - Controllers (request specs for the JSON API and admin routes)
- README at `engines/harness/README.md` documenting how to add a new
  prompt + workflow.

## Out of scope

- Standalone gem publication (deferred — the engine lives in-tree for now).
- DAG / parallel step execution (data model supports it; scheduler is phase 2).
- Tool/function calling registry (phase 2).
- Run replay, prompt version diffing, A/B traffic splitting (phase 1.5).
- Authentication beyond HTTP Basic (no per-user accounts).
- Telemetry egress to Langfuse/Helicone/LangSmith (explicitly not building).
- A RAG pipeline, vector DB, fine-tuning interface, agent runtime.
- Migrating the existing `opencode-reviewer` consumer to actually USE the
  harness (that's a follow-up — the harness ships as a self-contained
  engine with a docs example).

## Affected files

**New (engine skeleton):**
- `engines/harness/harness.gemspec`
- `engines/harness/Gemfile`
- `engines/harness/lib/harness.rb`
- `engines/harness/lib/harness/engine.rb`
- `engines/harness/lib/harness/version.rb`
- `engines/harness/app/controllers/harness/application_controller.rb`
- `engines/harness/app/views/layouts/harness/application.html.erb`
- `engines/harness/app/assets/images/harness/.keep` (placeholder)
- `engines/harness/bin/rails`
- `engines/harness/config/routes.rb`
- `engines/harness/README.md`

**New (engine app code):**
- `engines/harness/app/models/harness/application_record.rb`
- `engines/harness/app/models/harness/prompt_version.rb`
- `engines/harness/app/models/harness/run.rb`
- `engines/harness/app/models/harness/run_step.rb`
- `engines/harness/app/controllers/harness/runs_controller.rb`
- `engines/harness/app/controllers/harness/prompt_versions_controller.rb`
- `engines/harness/app/views/harness/runs/index.html.erb`
- `engines/harness/app/views/harness/runs/show.html.erb`
- `engines/harness/app/views/harness/prompt_versions/index.html.erb`
- `engines/harness/app/views/harness/prompt_versions/edit.html.erb`
- `engines/harness/app/services/harness/pricer.rb`
- `engines/harness/app/services/harness/prompt/resolver.rb`
- `engines/harness/app/services/harness/prompt/loader.rb`
- `engines/harness/app/services/harness/workflow.rb`
- `engines/harness/app/services/harness/workflow/runner.rb`
- `engines/harness/app/services/harness/chat.rb`

**New (engine data + config):**
- `engines/harness/db/migrate/20260612000001_create_harness_prompt_versions.rb`
- `engines/harness/db/migrate/20260612000002_create_harness_runs.rb`
- `engines/harness/db/migrate/20260612000003_create_harness_run_steps.rb`
- `engines/harness/config/pricing.yml` (vendored pricing table)
- `engines/harness/app/prompts/review/summary/v1.md.erb` (example code prompt)

**New (engine tests):**
- `engines/harness/test/test_helper.rb`
- `engines/harness/test/services/harness/pricer_test.rb`
- `engines/harness/test/services/harness/prompt/resolver_test.rb`
- `engines/harness/test/services/harness/prompt/loader_test.rb`
- `engines/harness/test/services/harness/workflow/runner_test.rb`
- `engines/harness/test/services/harness/chat_test.rb`
- `engines/harness/test/controllers/harness/runs_controller_test.rb`
- `engines/harness/test/controllers/harness/prompt_versions_controller_test.rb`
- `engines/harness/test/integration/harness/admin_flow_test.rb`

**Modified (host app):**
- `Gemfile` (add `gem "harness", path: "engines/harness"` + `gem "ruby_llm"`)
- `config/application.rb` (no change required if path gem auto-requires;
  else add `require "harness/engine"`)
- `config/routes.rb` (mount `Harness::Engine` at `/harness` for admin)
- `config/initializers/harness.rb` (provider config from ENV, optional — can
  live in the engine's own `engine.rb` instead)
- `db/schema.rb` (regenerated by `rails db:migrate`)

**Removed:** none.

## Implementation steps

1. **Scaffold the engine** — `mkdir -p engines/harness/{app,config,db,lib,test}`,
   write `harness.gemspec`, `Gemfile`, `lib/harness.rb`, `lib/harness/engine.rb`,
   `lib/harness/version.rb`, `bin/rails`, `config/routes.rb`,
   `app/controllers/harness/application_controller.rb`, and the engine README.
2. **Register the engine in the host app** — add `gem "harness", path:
   "engines/harness"` to the host `Gemfile`, add `gem "ruby_llm"`, run
   `bundle install`, mount `Harness::Engine` at `/harness` in
   `config/routes.rb`.
3. **Engine config + provider initialization** — `Harness.config` reads
   `ENV["OPENAI_API_KEY"]`, `ENV["XAI_API_KEY"]`,
   `ENV["MINIMAX_API_KEY"]`, `ENV["OPENROUTER_API_KEY"]`,
   `ENV["ZAI_API_KEY"]` (and base URLs for the OpenAI-compatible ones).
   `Harness::Engine` initializer calls `RubyLLM.configure` with these
   values. `config/pricing.yml` shipped with the engine; `Harness::Pricer`
   loads + caches it.
4. **Migrations + models** — three migrations for `harness_prompt_versions`,
   `harness_runs`, `harness_run_steps`. AR models with the right
   validations, associations, and scopes (`Run.recent`, `RunStep.failed`,
   etc.).
5. **Prompt::Loader + Prompt::Resolver** — `Loader` walks
   `app/prompts/**/v*.md.erb` and `*.yml` at boot, exposes a registry of
   `slug → { version, body, format }`. `Resolver` checks `harness_prompt_versions`
   for an unexpired override; falls back to the code registry; raises
   `Harness::Prompt::NotFound` if both miss.
6. **Workflow DSL + Runner** — `Harness::Workflow` is a class-level DSL
   that lets the host define `workflow :review_diff do step :summary,
   uses: "review.summary", with: ->(ctx) { ... }, model: "openai/gpt-5.2" end`.
   `Harness::Workflow::Runner` iterates steps, calls
   `Harness::Chat` for each, persists a `RunStep` per step with
   predecessor_id = prior step's id. The top-level `Run` is created at
   start with the workflow slug + input.
7. **Harness::Chat** — given a resolved prompt body, model, and input,
   calls `RubyLLM.chat(model:, provider:).with_instructions(body).ask(input)`,
   measures latency, extracts token counts and provider cost from the
   response, persists a `RunStep`, returns the response.
8. **Admin controllers + views** — `Harness::RunsController#index`/`#show`
   expose the ledger. `Harness::PromptVersionsController#index`/`#edit`/
   `#update` list code prompts + DB overrides and let an editor create a
   new `harness_prompt_versions` row (DB override). Hotwire views are
   minimal but functional.
9. **Tests** — Minitest coverage for each service object + request specs
   for both controllers. Mock `RubyLLM.chat` to keep tests hermetic
   (recording the call args + returning a stubbed response with token
   counts and a cost).
10. **Verification** — `bin/rails db:migrate`, `bin/rails test`, smoke
    check by booting the engine and rendering `/harness/runs` (or running
    a one-off workflow in `bin/rails runner`).

## Verification

- `bin/rails db:migrate` runs cleanly and creates the three harness tables
  in `storage/development.sqlite3`.
- `bin/rails test` passes with zero failures, zero errors. Coverage at
  minimum hits: Pricer, Prompt::Resolver, Prompt::Loader, Workflow::Runner,
  Chat, RunsController, PromptVersionsController.
- `bin/rails runner "puts Harness.config.providers.keys"` prints the five
  provider keys (env-driven — if keys are absent, prints nil entries; the
  test still passes).
- `bin/rails runner "Harness::Workflow.find(:review_diff).run(input:
  'hello')"` creates one `Run` + one `RunStep` and returns the response
  text (with Ruby LLM mocked or a stubbed response in test).
- `curl localhost:3000/harness/runs` returns 200 + JSON in dev; basic
  auth challenge in production with `HARNESS_ADMIN_PASSWORD` set.
- The engine README documents the full path: add prompt → add workflow →
  override prompt in production.

## Ralph Instructions

This is a non-phased Ralph-ready plan. The MVP is large (engine skeleton +
provider config + prompt registry + workflow engine + run ledger + admin +
tests) but logically one unit — a partial engine is unusable. Treat the
whole plan as one unit and run the standard Buck loop:

1. Run `/b-build` (or `/b-build-hard` for the Workflow::Runner + Chat
   pieces, which involve more design judgment) against this plan.
2. Run `/b-review` against this plan.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then
   re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and review/
   iteration artifacts.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If interrupted before completion, leave a clear note in memory and
   resume from the active plan or iterate artifact next iteration.

## Risks

- **Ruby LLM API drift.** Ruby LLM is on a 0.x → 1.x trajectory. If the
  `chat.with_instructions(...).ask(...)` chain doesn't match the pinned
  version, the Chat wrapper has to adapt. Mitigation: keep
  `Harness::Chat` as a thin adapter (5-10 lines) so the change is local.
- **Provider config without keys.** Tests run without real API keys, so
  the engine has to boot and resolve prompts without making network calls.
  Mitigation: lazy `RubyLLM.configure` — only call configure when a chat
  is actually issued; the Pricer + Resolver don't touch the network.
- **SQLite + Solid Queue + engine migrations.** Engines can have their
  own migration paths, but the host app's `db:migrate` has to find them.
  Mitigation: mount the engine and use `engine_name: "harness"` in the
  ActiveRecord base + add `Harness::Engine.paths["db/migrate"].to_a` to
  the host's migration paths via a Railtie hook in
  `lib/harness/engine.rb`.
- **Hotwire admin scope creep.** It's tempting to over-build the admin
  UI. Mitigation: the plan locks the admin to "view ledger + edit prompt
  body" — anything else goes to phase 1.5.
- **Extraction seam drift.** Accidentally referencing `OpencodeReviewer`
  constants from inside the engine. Mitigation: a simple
  `Harness::ExtractionGuardTest` that greps the engine for forbidden
  references to the host app's `app/` or lib paths.

## Recommended next step

`/b-build` — start with engine scaffold (step 1-2) using the standard
difficulty. Step 6-7 (Workflow::Runner + Chat) may warrant
`/b-build-hard` once we get there.
