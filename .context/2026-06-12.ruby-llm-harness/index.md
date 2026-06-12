---
status: active
subject: 2026-06-12.ruby-llm-harness
created: 2026-06-12
slug: ruby-llm-harness
type: plan
---

# Subject: Ruby LLM Harness

Intake + research + planning for a Rails-mountable engine that wraps Ruby LLM
and gives the team a single surface to define, version, override, and execute
LLM prompts and workflows across multiple providers.

## Artifacts

- [brainstorm-ruby-llm-harness.md](brainstorm-ruby-llm-harness.md) — loose first-draft plan
- [plan-ruby-llm-harness.md](plan-ruby-llm-harness.md) — bounded MVP plan (active)
- [review-ruby-llm-harness.md](review-ruby-llm-harness.md) — b-review of the MVP (passed)
- [draft-commit.md](draft-commit.md) — Conventional Commits message for `/b-commit`

## Sidecars

- `brainstorm-state-ruby-llm-harness.json` — interview state + last-AI hash

## Resolved questions (committed in the plan)

1. Ruby LLM 1.x API surface — use `RubyLLM.chat(model:, provider:).with_instructions(...).ask`. OpenAI-compatible providers configured with `c.openai_api_key` + `c.openai_api_base`.
2. DAG execution — hand-roll in MVP, data model already records predecessor_ids for phase 2.
3. Pricing data — vendor `config/pricing.yml`, `Harness::Pricer` looks up `(model, prompt_tokens, completion_tokens)`.
4. Admin UI — minimal Hotwire view: list prompts/versions + view ledger + edit prompt body. Diff/replay deferred to phase 1.5.
5. Tool calling — deferred. Use JSON-mode structured output in v1.
6. Auth — HTTP Basic in production via env vars; bypass in dev/test.
7. Extraction seam — `Harness::` module, engine name `harness`, all paths engine-relative.

## Status

`active` — `b-plan` + `b-build` + `b-review` complete. The buck-workflow
continues with `b-save` (memory + index) → `b-commit` (checkpoint).
