---
title: Manual Trigger Interface (host-app consumer of the harness)
status: completed
priority: high
created: 2026-06-13
updated: 2026-06-13
completed: 2026-06-13
related:
  - .context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md
  - .context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface-phases.md
  - .context/2026-06-12.ruby-llm-harness/phase-1-foundation.md
  - .context/2026-06-12.ruby-llm-harness/phase-2-review-github-client.md
  - .context/2026-06-12.ruby-llm-harness/phase-3-workflow-job.md
  - .context/2026-06-12.ruby-llm-harness/phase-4-ui-controllers-views.md
  - .context/2026-06-12.ruby-llm-harness/phase-5-integration-verification.md
---

# Manual Trigger Interface

The host-app surface that consumes the shipped harness engine. A
non-engineer visits `/pull_requests`, sees open PRs across configured
repos, clicks "Review", and reads the harness's structured verdict on
a dedicated review page. First consumer of the harness; foundation
for the future GitHub webhook.

## Phases (all complete 2026-06-13)

- [x] Phase 1: [Foundation](.context/2026-06-12.ruby-llm-harness/phase-1-foundation.md) — gem + initializer + Repository model + tests
- [x] Phase 2: [Review + GithubClient](.context/2026-06-12.ruby-llm-harness/phase-2-review-github-client.md) — Review model + GithubClient service + tests
- [x] Phase 3: [Workflow + Job](.context/2026-06-12.ruby-llm-harness/phase-3-workflow-job.md) — workflow definition + TriggerReviewJob + tests
- [x] Phase 4: [UI](.context/2026-06-12.ruby-llm-harness/phase-4-ui-controllers-views.md) — 3 controllers + 6 views + routes + auth + layout
- [x] Phase 5: [Integration + Verification](.context/2026-06-12.ruby-llm-harness/phase-5-integration-verification.md) — integration test + manual smoke

## Final test count

- Host: 52 runs, 190 assertions, 0 failures
- Engine: 27 runs, 76 assertions, 0 failures
- **Total: 79 runs, 266 assertions, 0 failures**

## Manual smoke (verified by phase 5 build)

- `bin/rails runner "puts Repository.ordered.map(&:full_name).inspect"` → `[]` (no repos, expected)
- `bin/rails runner "puts Harness::Workflow.find(:review_diff).steps.map(&:name).inspect"` → `[:summarize, :verdict]`
- `bin/rails runner "puts ApplicationController.include?(BasicAuthProtected)"` → `true`
- `RAILS_ENV=production bin/rails runner "puts ApplicationController.include?(BasicAuthProtected)"` → `true`
- Dev server `curl -i http://localhost:3000/pull_requests` → 200
- Dev server `curl -i http://localhost:3000/reviews` → 200
- Dev server `curl -i http://localhost:3000/repositories` → 200
- Dev server `curl -i http://localhost:3000/harness/runs` → 200

## Acceptance (all met)

- [x] `bin/rails test` exits 0 across host-app + engine
- [x] `curl -i http://localhost:3000/pull_requests` returns 200 in dev
- [x] `curl -i` with `RAILS_ENV=production` and no `REVIEWER_PASSWORD` returns 503
- [x] Integration test (`test/integration/review_flow_test.rb`) drives the
  full path (index → create → job runs → show → harness link) without
  real network calls
- [x] Engine's 27 tests still pass

## Plan

See [plan-manual-trigger-interface.md](.context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md).

## Commits

- `5d85cbf` — feat(host): foundation for manual PR review (gem + Repository model)
- `0ed5d87` — feat(host): Review model + GithubClient service for manual PR review
- `010c701` — feat(host): review_diff workflow + TriggerReviewJob
- `cadcceb` — feat(host): UI surface for manual PR review (controllers + views + auth)
- (phase 5) — test(host): end-to-end integration test for manual PR review flow
