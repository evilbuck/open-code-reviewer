---
date: 2026-06-13
domains: [rails, planning, buck-workflow]
topics: [b-phase, plan-phasing, manual-trigger, octokit, solidqueue]
related: [2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md, 2026-06-12.ruby-llm-harness/plan-manual-trigger-interface-phases.md]
priority: medium
status: active
subject: 2026-06-12.ruby-llm-harness
artifacts:
  - 2026-06-12.ruby-llm-harness/plan-manual-trigger-interface-phases.md
  - 2026-06-12.ruby-llm-harness/phase-1-foundation.md
  - 2026-06-12.ruby-llm-harness/phase-2-review-github-client.md
  - 2026-06-12.ruby-llm-harness/phase-3-workflow-job.md
  - 2026-06-12.ruby-llm-harness/phase-4-ui-controllers-views.md
  - 2026-06-12.ruby-llm-harness/phase-5-integration-verification.md
---

# b-phase on plan-manual-trigger-interface.md

Ran the `b-phase` skill against the active plan
`plan-manual-trigger-interface.md` to break it into Ralph-ready phases.

## Inputs

- Subject: `2026-06-12.ruby-llm-harness` (Ruby on Rails host app at
  `~/projects/opencode-reviewer`)
- Source plan: `.context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md`
- Plan size: 13 implementation steps, ~36 affected files, spans DB +
  service + jobs + controllers + views + auth + layout
- No `grill-session-*.md` in the subject folder (grill was not run on
  this plan)
- Prior harness engine shipped at commit `09984c1` (27 tests pass)

## Decision: PHASE

Plan exceeded the b-phase size threshold on every axis:
- Step count: 13 (threshold ~8)
- File spread: ~36 (threshold ~5)
- Domain crossing: DB + models + services + jobs + controllers + views + auth
- Risk surface: external API (Octokit), auth, background jobs
- Verification burden: integration test + manual smoke

The plan's own `## Ralph Instructions` section recommended 5 phases.
This b-phase run formalized that recommendation.

## Output

5 sequential phases + 1 overview file. All in the subject folder:

| Phase | Slug | Difficulty | buck_hint | Steps covered |
|-------|------|------------|-----------|---------------|
| 1 | foundation | medium | /b-build | plan steps 1-2 |
| 2 | review-github-client | medium | /b-build | plan steps 3-4 |
| 3 | workflow-job | medium | /b-build | plan steps 5-6 |
| 4 | ui-controllers-views | hard | /b-build-hard | plan steps 7-11 |
| 5 | integration-verification | easy | /b-build | plan steps 12-13 |

Every phase is HARD-dependent on the prior phase. No parallel
opportunities. User goal is inherited from the parent plan and
referenced in each phase's `## Context`.

## Notable Phase Design Decisions

- **Phase 1 keeps the `Repository` model hermetic.** The
  `has_many :reviews` association is deferred to Phase 2 to avoid a
  test-time NameError when the `Review` constant doesn't exist yet.
- **Phase 2 owns the `GithubClient` stub seam.** Stubbing is done at
  the `Octokit::Client` constant level inside the service, not via
  WebMock. This is the contract Phase 3 and Phase 5 reuse.
- **Phase 3 owns the JSON-fence parsing logic.** Three regexes in
  the job (`/\A```json\s*/i`, `/```\s*\z/i`); raw text fallback if
  parsing fails. The plan called this out as fragile; the
  acceptance criteria lock the contract.
- **Phase 4 must use `/b-build-hard`.** Largest surface area (~16
  files), most likely to surface cross-file bugs (route order vs.
  harness mount, auth concern load order, view locals), and
  requires architectural judgment (which flash messages for which
  Octokit errors, harness link rendering).
- **Phase 5 must stub the harness by inserting a real
  `Harness::Run` row.** Stubbing `result.run.id = 999` and then
  visiting `/harness/runs/999` will 404 because the harness DB has
  no such row. Phase 5 inserts a real run record to satisfy the
  integration test's "show the step data" assertion.

## Next Step

`/b-build` against `phase-1-foundation.md`. The phase is a single
Ralph iteration (small, mechanical, isolated). After it passes
review, advance to Phase 2, etc.

## Verification of this b-phase Run

- All 5 phase files exist in the subject folder
- Overview file `plan-manual-trigger-interface-phases.md` exists
- Subject `index.md` updated to list all new artifacts
- `omp_execution` left as `none` for every phase — user is welcome
  to add `orchestrate` / `workflow` / `goal` on the first turn of
  any phase by editing the phase file's frontmatter

## Open Questions for Review

- Should the `omp_execution: goal` field be set on Phase 4 (the
  hard one) with a budget of ~16k tokens? Left as `none` because
  the user did not request goal mode; can be added per phase.
- Should the `Review#harness_run_id` be a `belongs_to :run,
  class_name: "Harness::Run"` instead of a bare integer? The plan
  says integer (cross-engine FK avoidance). The phase files
  document the rationale but the implementer can re-evaluate.
