---
date: 2026-06-13
domains: [rails, planning, buck-workflow, oauth]
topics: [b-phase, plan-phasing, github-oauth, omniauth, multi-user, sessions, partial-unique-index]
related:
  - 2026-06-13.github-oauth-connect/plan-github-oauth-connect.md
  - 2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - 2026-06-13.github-oauth-connect/phase-1-user-foundation.md
  - 2026-06-13.github-oauth-connect/phase-2-omniauth-wiring.md
  - 2026-06-13.github-oauth-connect/phase-3-connect-flow.md
  - 2026-06-13.github-oauth-connect/phase-4-scope-existing.md
  - 2026-06-13.github-oauth-connect/phase-5-disconnect-verify.md
  - 2026-06-12.ruby-llm-harness/manual-trigger-phasing-2026-06-13.md
priority: medium
status: active
subject: 2026-06-13.github-oauth-connect
artifacts:
  - 2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - 2026-06-13.github-oauth-connect/phase-1-user-foundation.md
  - 2026-06-13.github-oauth-connect/phase-2-omniauth-wiring.md
  - 2026-06-13.github-oauth-connect/phase-3-connect-flow.md
  - 2026-06-13.github-oauth-connect/phase-4-scope-existing.md
  - 2026-06-13.github-oauth-connect/phase-5-disconnect-verify.md
---

# b-phase on plan-github-oauth-connect.md

Ran the `b-phase` skill against the active plan
`plan-github-oauth-connect.md` to break it into Ralph-ready phases.

## Inputs

- Subject: `2026-06-13.github-oauth-connect` (Ruby on Rails host app
  at `~/projects/opencode-reviewer`)
- Source plan:
  `.context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md`
- Plan size: 16 implementation steps, ~31 affected files (17 new +
  14 modified), spans DB migration + AR encryption + User model +
  OmniAuth strategy + 4 new controllers + 1 new view + multi-file
  scope changes + a job update + a README
- No `grill-session-*.md` in the subject folder (grill was not run
  on this plan)
- Prior manual-trigger build shipped at the previous session
  (79 baseline runs, 0 failures — confirmed via
  `bin/rails test test/ engines/harness/test/`)

## Decision: PHASE

Plan exceeded the b-phase size threshold on every axis:

- Step count: 16 (threshold ~8)
- File spread: ~31 (threshold ~5)
- Domain crossing: DB + models + auth (OmniAuth) + services + jobs +
  controllers + views + integration test
- Risk surface: external OAuth provider, encrypted token storage,
  partial-unique index migration, multi-user scope changes
- Verification burden: end-to-end integration test + manual smoke
  against real GitHub OAuth

The plan's own `## Implementation steps` section sketched 5 phases.
This b-phase run formalized that recommendation.

## Decisions closed in this run

Three open questions from the plan's `## Risks` were closed during
phasing:

1. **Partial-unique index for `repositories`** — use partial unique
   indexes (one for `user_id IS NULL`, one for `user_id IS NOT NULL`).
   The `where:` clause on `add_index` works in both SQLite and
   PostgreSQL. No `NULLS NOT DISTINCT` needed. Implemented in
   Phase 1.
2. **OmniAuth `request_phase` CSRF** — add
   `omniauth-rails_csrf_protection` gem. Cost: one extra gem.
   Benefit: standard CSRF posture, no hand-rolled protection. The
   layout's "Sign in" button is `button_to` (form-POST), not
   `link_to` (GET). Implemented in Phase 2.
3. **Active Record encryption keys** — let Rails 8 auto-generate
   the keys on first use. No credentials setup. The follow-up is
   to move keys into credentials once production data exists.
   Implemented in Phase 1.

## Output

5 sequential phases + 1 overview file. All in the subject folder.

| Phase | Slug | Difficulty | buck_hint | Steps covered |
|-------|------|------------|-----------|---------------|
| 1 | user-foundation | medium | /b-build | plan steps 1, 2 (partial), 4 (partial) |
| 2 | omniauth-wiring | medium | /b-build | plan steps 3, 4 (sign-in form), 5, 6, 7, 16 (partial) |
| 3 | connect-flow | medium | /b-build | plan steps 8 (partial), 9, 10, 11 (partial) |
| 4 | scope-existing | medium | /b-build | plan steps 8 (partial), 12, 13, 14 (partial), 15 |
| 5 | disconnect-verify | easy | /b-build | plan steps 14 (rest), 15 (full), 16 |

Every phase is HARD-dependent on the prior phase. No parallel
opportunities. User goal is inherited from the parent plan and
referenced in each phase's `## Context`.

## Notable Phase Design Decisions

- **Phase 1 keeps the `Repository` model's `validates :owner,
  uniqueness: { scope: :name }` removed.** The validation assumed
  global uniqueness; the new partial unique index is the source
  of truth. The test in `test/models/repository_test.rb` is
  updated to exercise the new partial unique index with
  `assert_raises(ActiveRecord::RecordNotUnique, SQLite3::ConstraintException)`
  (portable across SQLite and PostgreSQL).
- **Phase 1 splits `SessionsController#destroy` into two pieces.**
  The Phase 1 file has a stub that just clears the session; the
  Phase 5 upgrade adds the encrypted-token clearing. The route
  `DELETE /auth/github` is added in Phase 5. This avoids a
  "file exists but isn't routed" state across the middle phases.
- **Phase 2 honors the open-redirect risk on `omniauth.origin`.**
  The callback only honors `origin` if it starts with `/`
  (same-origin). Without this check, an attacker can set
  `state=...&origin=https://evil.example.com/` and the victim
  lands on the attacker's site after OAuth. Documented in
  Phase 2's Risks section.
- **Phase 3 uses a partial unique index check pattern that
  doesn't rely on `previously_new_record?`** (which doesn't exist
  in Rails 6+). The idiomatic pattern is
  `existed = Repository.where(...).exists?` before the
  `find_or_create_by` call. Documented in Phase 3's
  Implementation Details.
- **Phase 4 owns the test-helper design decision.** The plan
  doesn't lock in a `sign_in_as(user)` pattern. The
  acceptance criterion deliberately defers the choice to the
  implementer; the recommended pattern is a test-only route +
  controller guarded by `Rails.env.test?`. The phase file
  documents the options.
- **Phase 4's destroy ownership check is enforced at the
  controller, not the view.** The view conditionally renders
  the destroy button (Phase 3), but the controller's
  `current_user.repositories.find_by(id: ...)` is the source
  of truth. A user who loses ownership between page load and
  click gets a 404.
- **Phase 5 must run the full integration test in
  single-worker mode.** The `test/integration/github_oauth_flow_test.rb`
  uses `OmniAuth.config.test_mode = true` and stubs
  `Octokit::Client` at the constant level. Concurrent tests
  could race on the global mock state. The test sets
  `parallelize(workers: 1)` (matching the existing
  `review_flow_test.rb` pattern).
- **`omp_execution` left as `none` for every phase** — user is
  welcome to add `orchestrate` / `workflow` / `goal` on the
  first turn of any phase by editing the phase file's
  frontmatter, but no phase requires it.

## Open Follow-Ups (Out of Scope)

- Connect-page pagination (default 30-repo cap from
  `Octokit::Client#repositories`).
- Webhook installation via
  `POST /repos/:owner/:name/hooks` (separate from OAuth scope;
  needs per-repo calls).
- PR commenting (new harness workflow step; out of scope per the
  plan).
- Org-level connections (`Octokit#organizations`).
- Move AR encryption keys from auto-generation to credentials
  (once production data exists).

## Verification of this b-phase Run

- All 5 phase files exist in the subject folder
- Overview file `plan-github-oauth-connect-phases.md` exists
- Subject `index.md` updated to list all new artifacts
- Backlog: 5 per-phase items created; Phase 1 added to the
  active queue; the parent `github-oauth-connect.md` item is
  archived (superseded by the phase items)
- Baseline test count confirmed: 79 runs (52 host + 27 engine)
  via `bin/rails test test/ engines/harness/test/`

## Next Step

`/b-build` against `phase-1-user-foundation.md`. The phase is a
single Ralph iteration (medium difficulty, ~10 files including
tests, hermetic — no UI, no OmniAuth). After it passes review,
advance to Phase 2, etc.
