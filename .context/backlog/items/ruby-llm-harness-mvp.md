---
title: Ruby LLM Harness MVP
status: completed
priority: high
created: 2026-06-12
updated: 2026-06-12
completed: 2026-06-12
related:
  - engines/harness/
  - .context/2026-06-12.ruby-llm-harness/plan-ruby-llm-harness.md
  - .context/2026-06-12.ruby-llm-harness/review-ruby-llm-harness.md
---

# Ruby LLM Harness MVP

Rails-mountable engine wrapping Ruby LLM 1.16. Mounted at `/harness` in the
host app. 27 tests, 76 assertions, 0 failures. End-to-end smoke test
succeeds.

Delivered:

- Engine skeleton (gemspec, lib, config, db, test, README)
- 5-provider driver config (openai, xai, minimax, openrouter, zai-coding-plan)
- Code + DB hybrid prompt registry
- Class-level workflow DSL + sequential Runner with predecessor_ids
- Run ledger with token/cost/latency capture
- JSON API + Hotwire admin views (Runs, Prompt versions editor)
- HTTP Basic Auth in production, bypass in dev/test
- Extraction-seam test

Deferred to phase 2: DAG execution, tool calling, run replay, prompt
diffing, A/B traffic split. Deferred to phase 1.5: standalone gem publication.
