# Memory index

This file is the entry point for session memory. Newest entries are at the top.

| Date       | Subject                              | Topics                                                | Status     |
|------------|--------------------------------------|-------------------------------------------------------|------------|
| 2026-06-13 | 2026-06-12.ruby-llm-harness          | buck-workflow, b-build, phased-plan, manual-trigger   | active     |
| 2026-06-13 | 2026-06-12.ruby-llm-harness          | b-phase, plan-phasing, manual-trigger, octokit        | active     |
| 2026-06-12 | 2026-06-12.ruby-llm-harness          | rails-engine, ruby-llm, prompt-registry, workflow     | active     |

## Subjects

- **2026-06-12.ruby-llm-harness** — Rails-mountable engine wrapping Ruby LLM
  for prompt + workflow management. Two plans: (1) the harness MVP ships
  with code-first prompt registry (with DB override), linear workflow
  engine, run ledger with token/cost/latency capture, and a minimal
  Hotwire admin UI. 27 tests pass at commit `09984c1`. See
  `ruby-llm-harness-mvp-2026-06-12.md`. (2) the manual trigger interface
  is the host-app surface that consumes the harness; broken into 5
  phases (foundation → review + github client → workflow + job → UI →
  integration). See `manual-trigger-phasing-2026-06-13.md`. All 5 phases
  shipped 2026-06-13; final test count 79 runs (52 host + 27 engine),
  0 failures. See `manual-trigger-build-2026-06-13.md` (to be written).
