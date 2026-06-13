---
status: active
date: 2026-06-13
subject: 2026-06-12.ruby-llm-harness
topics: [phasing, rails-controller, github, octokit, solidqueue, manual-trigger, host-app, code-review]
source_plan: plan-manual-trigger-interface.md
phases: 5
format: discrete
---

# Phased Plan: Manual Trigger Interface

> Derived from [plan-manual-trigger-interface.md](plan-manual-trigger-interface.md)

## Overview

- **Total phases**: 5
- **Rationale**: The plan spans DB + service layer + background jobs + three
  controllers + six views + auth + layout — 13 implementation steps and
  ~36 affected files. Exceeds the b-phase size threshold on every axis
  (step count, file spread, domain crossing, risk surface). The plan
  itself recommends phasing in its `## Ralph Instructions` section; this
  overview formalizes that recommendation.
- **Estimated total effort**: 4-6 Ralph iterations (1 each for phases
  1, 2, 5; 1-2 each for phases 3, 4)
- **Difficulty mix**: 3 medium (P1, P2, P3), 1 hard (P4), 1 easy (P5)

## Phase Summary

| Phase | Status | Difficulty | omp_execution | File |
|-------|--------|------------|---------------|------|
| 1: Foundation | pending | medium | none | [phase-1-foundation.md](phase-1-foundation.md) |
| 2: Review + GithubClient | pending | medium | none | [phase-2-review-github-client.md](phase-2-review-github-client.md) |
| 3: Workflow + Job | pending | medium | none | [phase-3-workflow-job.md](phase-3-workflow-job.md) |
| 4: UI — Controllers, Views, Routes, Auth, Layout | pending | hard | none | [phase-4-ui-controllers-views.md](phase-4-ui-controllers-views.md) |
| 5: Integration + Verification | pending | easy | none | [phase-5-integration-verification.md](phase-5-integration-verification.md) |

`omp_execution` is `none` for all phases — the user is welcome to add
`orchestrate` / `workflow` / `goal` on the first turn of any phase by
editing the phase file's frontmatter, but no phase requires it.

## Dependency Matrix

| From → To | Type | Reason |
|-----------|------|--------|
| Phase 1 → Phase 2 | HARD | Phase 2's `Review` model has FK → `repositories` (Phase 1). `GithubClient` depends on the `octokit` gem being resolved (Phase 1). |
| Phase 2 → Phase 3 | HARD | `TriggerReviewJob` (Phase 3) loads `Review`, calls `mark_running!`/`mark_succeeded!`/`mark_failed!` (Phase 2), and calls `GithubClient.new` (Phase 2). |
| Phase 3 → Phase 4 | HARD | Controllers (Phase 4) call `TriggerReviewJob.perform_later` (Phase 3) on create; show page links to `/harness/runs/:id` populated by Phase 3. |
| Phase 4 → Phase 5 | HARD | Integration test (Phase 5) drives the full route surface built in Phase 4. |

## Dependency Diagram

```
Phase 1 ──→ Phase 2 ──→ Phase 3 ──→ Phase 4 ──→ Phase 5
(Foundation)  (Review +  (Workflow  (UI)        (Integration +
              GitHub      + Job)                  Verification)
              Client)
```

**Legend:**
- `──→` = HARD dependency (blocking)

## Dependency Details

- **Phase 2 HARD-depends on Phase 1**: The `reviews` migration adds a
  `repository_id` foreign key to the `repositories` table created in
  Phase 1. Running the Phase 2 migration before Phase 1's migration
  will fail. The `octokit` gem must be resolved by `bundle install`
  in Phase 1 before `GithubClient` (which uses `Octokit::Client.new`)
  can be loaded.
- **Phase 3 HARD-depends on Phase 2**: `TriggerReviewJob#perform`
  reads and writes `Review` rows via the state machine methods
  introduced in Phase 2. Without the model, the job file is not
  loadable.
- **Phase 4 HARD-depends on Phase 3**: `PullRequestsController#create`
  calls `TriggerReviewJob.perform_later`. Without the job class
  loaded, Rails autoloading will raise at request time, not boot
  time — meaning the routes file looks valid but the first POST
  crashes. The test for `create` would also fail because it
  asserts `assert_enqueued_with(job: TriggerReviewJob)`.
- **Phase 5 HARD-depends on Phase 4**: The integration test drives
  real HTTP requests through the route surface. Without routes
  registered, the test cannot run.

## Parallel Opportunities

None. Every phase is on the critical path. Phases 1-2 could in theory
be merged into a single "Foundation + Data" phase, but the file count
would exceed the 5-file comfort threshold and the test surface
(Repository model + Review model + GithubClient) would crowd a single
Ralph iteration. Keep them split.

## Execution Plan

Per the buck-workflow, each phase is a single Ralph mini-cycle:

1. `/b-build` (or `/b-build-hard` for Phase 4) against the phase file
2. `/b-review` against the phase file
3. If `iterate-*.md` is produced, `/b-iterate`, then re-`/b-review`
4. `/b-save` to consolidate memory and update the subject's `index.md`
5. `/b-commit` to checkpoint durable state
6. `ralph_done` to advance to the next phase

**Phase 4 must use `/b-build-hard`.** It is the largest phase by file
count (~16 files), the most likely to surface cross-file integration
bugs (route order vs. harness mount, auth concern load order, layout
partials vs. engine helpers), and the phase where architectural
judgment is most needed (which flash messages to surface for which
Octokit errors, how to render the harness link without an inline
include, how to gate the layout nav from the auth challenge).

## Notes for Future Agents

- The harness engine is at commit `09984c1` (27 tests pass). If
  `bin/rails test` shows engine tests failing, the harness has
  drifted; pin the engine to that commit before continuing.
- `bin/rails db:migrate` is required after Phase 1 and after
  Phase 2. Phases 3-5 do not add migrations.
- `bin/rails test` must stay green at the end of every phase.
  If a phase leaves the suite red, do not start the next phase.
- The plan's "Recommended next step" (the last line of the source
  plan) says `/b-phase` — that is what produced this file. The
  next step after this overview is `/b-build` against Phase 1.
- The plan's "Out of scope" section lists features that are
  explicitly NOT in this work (webhooks, OAuth, per-repo tokens,
  PR commenting, pagination, PR list caching, DAG, tool calling,
  prompt replay/diff, token rotation UI). Do not pull any of
  these into a phase even if they seem easy — they are deferred
  by design.
- The host app is currently empty (`app/models/`, `app/controllers/`,
  `app/jobs/`, `app/views/` only contain Rails boilerplate).
  Phases 1-4 populate these directories. Phase 5 is the first
  time the whole path is exercised.
