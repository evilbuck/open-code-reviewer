---
status: completed
subject: 2026-06-12.ruby-llm-harness
created: 2026-06-12
slug: ruby-llm-harness
type: plan
completed: 2026-06-13
---

# Subject: Ruby LLM Harness

Intake + research + planning for a Rails-mountable engine that wraps Ruby LLM
and gives the team a single surface to define, version, override, and execute
LLM prompts and workflows across multiple providers.

## Artifacts

- [brainstorm-ruby-llm-harness.md](brainstorm-ruby-llm-harness.md) — loose first-draft plan
- [plan-ruby-llm-harness.md](plan-ruby-llm-harness.md) — bounded MVP plan (shipped, commit `09984c1`)
- [review-ruby-llm-harness.md](review-ruby-llm-harness.md) — b-review of the MVP (passed)
- [draft-commit.md](draft-commit.md) — Conventional Commits message for `/b-commit`
- [plan-manual-trigger-interface.md](plan-manual-trigger-interface.md) — host-app manual PR review trigger (shipped, HEAD `cadcceb`+`5d2d7d4`-ish)
- [plan-manual-trigger-interface-phases.md](plan-manual-trigger-interface-phases.md) — phased breakdown (5 phases, all complete)
- [phase-1-foundation.md](phase-1-foundation.md) — gem + Repository model — **completed 2026-06-13**
- [phase-2-review-github-client.md](phase-2-review-github-client.md) — Review model + GithubClient — **completed 2026-06-13**
- [phase-3-workflow-job.md](phase-3-workflow-job.md) — workflow + TriggerReviewJob — **completed 2026-06-13**
- [phase-4-ui-controllers-views.md](phase-4-ui-controllers-views.md) — controllers + views + routes + auth + layout — **completed 2026-06-13**
- [phase-5-integration-verification.md](phase-5-integration-verification.md) — integration test + smoke — **completed 2026-06-13**
- [draft-commit-phase-1.md](draft-commit-phase-1.md) — Phase 1 commit message
- [draft-commit-phase-2.md](draft-commit-phase-2.md) — Phase 2 commit message
- [draft-commit-phase-3.md](draft-commit-phase-3.md) — Phase 3 commit message
- [draft-commit-phase-4.md](draft-commit-phase-4.md) — Phase 4 commit message
- [draft-commit-phase-5.md](draft-commit-phase-5.md) — Phase 5 commit message

## Sidecars

- `brainstorm-state-ruby-llm-harness.json` — interview state + last-AI hash

## Resolved questions (committed in the MVP plan)

1. Ruby LLM 1.x API surface — use `RubyLLM.chat(model:, provider:).with_instructions(...).ask`. OpenAI-compatible providers configured with `c.openai_api_key` + `c.openai_api_base`.
2. DAG execution — hand-roll in MVP, data model already records predecessor_ids for phase 2.
3. Pricing data — vendor `config/pricing.yml`, `Harness::Pricer` looks up `(model, prompt_tokens, completion_tokens)`.
4. Admin UI — minimal Hotwire view: list prompts/versions + view ledger + edit prompt body. Diff/replay deferred to phase 1.5.
5. Tool calling — deferred. Use JSON-mode structured output in v1.
6. Auth — HTTP Basic in production via env vars; bypass in dev/test.
7. Extraction seam — `Harness::` module, engine name `harness`, all paths engine-relative.

## Resolved questions (committed in the manual-trigger plan)

1. GitHub auth — single `GITHUB_TOKEN` env var (PAT). One token, all configured repos.
2. Review persistence — `Review` AR model in the host app, with `harness_run_id` → `harness_runs.id` (integer, no FK).
3. Repo config — `Repository` table listing `owner/name` pairs. Editor UI to add/remove.
4. GitHub library — `octokit ~> 9.0`.
5. Diff transport — fetched on demand by the job (not at click time) — keeps `index` fast.
6. Workflow shape — 2 steps: `summarize` (existing prompt) → `verdict` (new, JSON).
7. Background — SolidQueue. `TriggerReviewJob` extends `ApplicationJob`.
8. Auth — HTTP Basic in prod via `REVIEWER_USER` / `REVIEWER_PASSWORD`; bypass in dev/test.
9. LLM model — `openai/gpt-5.2` for both workflow steps.
10. Review state machine — `pending | running | succeeded | failed`.
11. Multi-PR support — one click = one `Review` row. No batching in MVP.
12. Re-triggering — allowed; creates a new `Review` row.
13. PR data drift — job re-fetches and asserts `head_sha`; mismatch → failed.

## Status

`completed` — 2026-06-13. Harness MVP shipped at commit `09984c1` (27 tests).
Manual-trigger MVP shipped across 5 phases (`5d85cbf` → `cadcceb` → …).
Final test count: 79 runs (52 host + 27 engine), 266 assertions, 0 failures.

The host app now supports:
- `/pull_requests` (root) — list open PRs across all configured repos
- `/reviews` — list of past reviews; `/reviews/:id` shows verdict + link to `/harness/runs/:id`
- `/repositories` — full CRUD for configured `owner/name` pairs
- `/harness/*` — engine mount (harness's own HTTP Basic)
- HTTP Basic on the host app in production (`REVIEWER_USER` / `REVIEWER_PASSWORD`)

A non-engineer can hit `/pull_requests`, see open PRs, click "Review",
read the harness's structured verdict on `/reviews/:id`, and follow
the deep link to `/harness/runs/:id` for the full step-level ledger.

Out-of-scope items still deferred: webhooks, OAuth, per-repo tokens,
PR commenting, pagination, PR list caching, DAG, tool calling,
prompt replay/diff, token rotation UI.
