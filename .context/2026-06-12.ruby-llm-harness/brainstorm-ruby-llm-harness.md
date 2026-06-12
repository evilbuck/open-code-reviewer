# Plan: Ruby LLM Harness for Prompt + Workflow Management

**Status:** draft
**Subject:** 2026-06-12.ruby-llm-harness
**Date:** 2026-06-12
**Slug:** ruby-llm-harness

## User Goal

The harness is a **Rails-mountable engine** that wraps [Ruby LLM](https://rubyllm.com/) and gives a small team a single, governed surface to **define, version, override, and execute LLM prompts and workflows** across multiple providers. It starts as the backbone of the `opencode-reviewer` product, but is **designed for extraction into a standalone gem** once the shape stabilizes — the gem is a future deliverable, not an MVP requirement.

Success looks like: a developer adding a new review-style prompt + 3-step workflow takes one PR, not three days; a non-engineer (PM/QA) can override a single prompt body in production without redeploy; every run is traceable end-to-end with cost, latency, model, and output captured.

## What we might build

A Rails engine (`Harness::Engine`) living at `engines/harness/` (extracted as a gem later) with four layers, bottom-up:

1. **Driver layer (Ruby LLM)** — already exists. We configure `RubyLLM.configure` once with all five providers from `opencode.jsonc` (openai, xai, minimax, openrouter, zai-coding-plan). Provider registry keyed by `provider/model` string.
2. **Prompt registry (hybrid storage)** — see Q3 answer. Code-first templates at `engines/harness/app/prompts/<slug>/v<n>.md.erb` (or `.yml` for structured prompts with tool schemas). DB mirror table `harness_prompt_versions` for runtime overrides. Resolution order: DB override (if present + not expired) → code version (default) → 404.
3. **Workflow engine (layered, MVP = a, full = d)** — see Q2 answer. MVP ships a `Harness::Workflow` class with a step DSL. Each step is `{ uses: "prompt.slug", with: {...}, model: "...", tools: [...] }`. Steps run sequentially in MVP; the data model supports DAG/parallel later (steps reference predecessors by name, runs persist per-step state). No DAG scheduler in MVP — that's a phase 2 milestone.
4. **Run ledger + observability** — `harness_runs` and `harness_run_steps` tables capture every invocation: prompt version, model, provider, tokens in/out, cost (computed from a pricing table), latency, output (truncated), error class. Exposed via a JSON API and a minimal admin view.

Bonus: a tiny **admin UI** (Rails engine routes + Hotwire) that lists prompts/versions/runs and lets an editor override a prompt body in the DB. Not in MVP if scope tightens — defer to phase 1.5.

## Why it matters

- The team already juggles 5 providers, 7 models, 2M-token context windows. Each new prompt today is a hand-rolled service object with no observability, no versioning, no override path.
- "OpenCode reviewer" is the first concrete consumer: a multi-step review pipeline (gather diff → static analysis summary → LLM critique → structured verdict) needs exactly this harness.
- Future consumers (test-generation, doc-summarization, incident triage) inherit the same shape with zero new infrastructure per workflow.

## Constraints / preferences

- **Stack:** Rails 8.1.3, SQLite (dev/test), Solid Queue (already in `Gemfile`), Hotwire, importmap, propshaft. No Redis, no Sidekiq, no Postgres-specific features.
- **Gem layout:** `engines/harness/` as a path-mounted Rails engine from day one, even though we won't publish to RubyGems until the shape stabilizes. This forces the gem-friendly boundary (no leaks into host app's `app/`).
- **Ruby LLM version:** pin to current `main` (or latest `0.x` release) — check for Rails 8.1 + Ruby 3.x compat during b-research.
- **No telemetry egress.** Token counts and run data stay in-app; no Langfuse/Helicone/LangSmith integration in MVP.
- **Provider compatibility:** all five providers in `opencode.jsonc` must work end-to-end before MVP closes — including openrouter passthrough and the custom `baseURL` providers (minimax, zai-coding-plan).

## Open questions

These are the forks b-research should resolve before b-plan:

1. **Ruby LLM API surface** — what's the stable 1.x interface for `chat`, `embed`, `with_tool`, `with_params`? Which provider features (vision, structured output, tool calling) are uniformly supported? (Will check upstream docs and CHANGELOG.)
2. **DAG execution model** — should we adopt an existing Ruby graph lib (e.g. `concurrent-ruby`'s `Promises.zip`), or hand-roll a `Workflow::Graph` with topological execution? Recommend hand-roll in MVP — single dependency, full control over persisted state.
3. **Pricing data source** — RubyLLM doesn't ship a pricing table. Should we vendor `config/harness/pricing.yml`, scrape a public source, or compute from prompt/output token counts only and skip USD cost? Default: vendor the table, freeze per release.
4. **Admin UI scope** — is "edit prompt body + view run ledger" enough for phase 1, or do we need run replay, diff between versions, and A/B traffic split? Default MVP: view-only ledger + edit body; defer the rest.
5. **Tool/function calling** — does any planned workflow need it? `opencode-reviewer` v1 can probably do review with plain chat + structured output (JSON mode). If yes, the harness needs a `tools:` registry. Decision needed before b-research closes.
6. **Auth/multi-user** — single-user (local dev) for MVP, or do we need authentication on the admin UI? Default: defer; gate the admin routes behind a basic auth in production.
7. **Extraction seam** — what naming/namespace conventions do we adopt now to make the future gem split painless? Recommend: top-level `Harness::` module, engine name `harness`, all paths relative to engine root. Confirm with team.

## Brainstorm notes

- **Why a harness and not just a service object?** Three reasons surface from the current pain: (1) we need the same prompt+model pair in three contexts (reviewer CLI, reviewer web, batch eval), (2) we need per-prompt observability, (3) we need a non-engineer override path. A service-object per prompt solves none of these.
- **Why hybrid storage (Q3 = c) and not pure DB?** Pure DB loses git review on prompt changes — the worst kind of regression in an LLM app. Pure code forces a deploy for every tweak. Hybrid keeps git as the source of truth with a DB escape hatch for emergencies and per-tenant overrides. Cost: one extra `prompt_versions` table and a resolver.
- **Why layered workflows (Q2 = d) and not DAG-only?** Building a DAG engine before we have a second consumer is over-engineering. The MVP linear chain exercises the data model; the DAG scheduler drops in as phase 2 without migration churn because steps already declare predecessors in the run ledger.
- **Ruby LLM fit check** — the gem's `RubyLLM.chat(model: "...")` API is exactly the unit we'll wrap. Per-provider model strings already work in the harness config (e.g. `zai-coding-plan/glm-5.1`, `minimax-coding-plan/MiniMax-M2.7-highspeed`). The one gap to verify: custom `baseURL` for minimax/zai — Ruby LLM's `OpenAI` adapter takes `base_url:` in `RubyLLM.configure`, which matches what we need.
- **Solid Queue alignment** — workflows are natural ActiveJob candidates. Each `Harness::Workflow#run` enqueues one `WorkflowRunJob`; long steps can `wait` between themselves via step-level jobs. This keeps the engine Rails-idiomatic and uses what we already have.
- **What we're explicitly NOT building** — a generic LLM agent runtime, a vector DB, a RAG pipeline, a fine-tuning interface, a prompt marketplace. The harness is the boring substrate; smart things live *on top* of it.

## Suggested next step

`/b-research` — verify Ruby LLM API surface, provider config for custom `baseURL`s, and confirm the engine layout is gem-friendly. Open questions 1, 5, 6 are the hard blockers; the rest can default and be revisited.
