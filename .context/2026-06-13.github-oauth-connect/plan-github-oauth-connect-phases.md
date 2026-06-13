---
status: active
date: 2026-06-13
subject: 2026-06-13.github-oauth-connect
topics: [phasing, rails, oauth, omniauth, github, multi-user, sessions, repositories]
source_plan: plan-github-oauth-connect.md
phases: 5
format: discrete
memory:
  - memory/github-oauth-flow-b-save-2026-06-13.md
  - memory/github-oauth-all-phases-complete-2026-06-13.md
---

# Phased Plan: GitHub OAuth Connect + Repo Selection

> Derived from [plan-github-oauth-connect.md](plan-github-oauth-connect.md)

## Overview

- **Total phases**: 5
- **Rationale**: The plan spans DB migration + AR encryption + a new
  `User` model + OmniAuth strategy + 4 new controllers + 1 new view +
  multi-file scope changes + a job update + a README. 16 implementation
  steps and ~31 affected files (17 new + 14 modified). Exceeds the
  b-phase size threshold on every axis. The plan's own
  `## Implementation steps` section sketches 5 phases; this overview
  formalizes that recommendation.
- **Estimated total effort**: 5-6 Ralph iterations (1 each for P1, P2,
  P3; 1 for P4; 1 for P5). Phase 4 may need a second pass if the test
  file updates surface a hidden coupling.
- **Difficulty mix**: 4 medium (P1, P2, P3, P4) + 1 easy (P5)

## Phase Summary

| Phase | Status | Difficulty | omp_execution | File |
|-------|--------|------------|---------------|------|
| 1: User model + session foundation | completed | medium | none | [phase-1-user-foundation.md](phase-1-user-foundation.md) |
| 2: OmniAuth wiring + callback | completed | medium | none | [phase-2-omniauth-wiring.md](phase-2-omniauth-wiring.md) |
| 3: Connect flow (repos list + selection) | completed | medium | none | [phase-3-connect-flow.md](phase-3-connect-flow.md) |
| 4: Scope existing flows to current_user | completed | medium | none | [phase-4-scope-existing.md](phase-4-scope-existing.md) |
| 5: Disconnect + integration verification | completed | easy | none | [phase-5-disconnect-verify.md](phase-5-disconnect-verify.md) |

`omp_execution` is `none` for all phases — the user is welcome to add
`orchestrate` / `workflow` / `goal` on the first turn of any phase by
editing the phase file's frontmatter, but no phase requires it.

## Dependency Matrix

| From → To | Type | Reason |
|-----------|------|--------|
| Phase 1 → Phase 2 | HARD | Phase 2's `Auth::CallbacksController#github` upserts a `User` row (Phase 1). The session helper `current_user` (Phase 1) is what `session[:user_id]` resolves to. |
| Phase 1 → Phase 3 | HARD | `Repositories::ConnectsController` calls `current_user` (Phase 1) to know which GitHub identity to list repos for. |
| Phase 1 → Phase 4 | HARD | `RepositoriesController#index` and `PullRequestsController#index` both call `current_user.repositories` (Phase 1). The `Repository.user` association is the new FK introduced in Phase 1's migration. |
| Phase 2 → Phase 3 | HARD | The connect flow assumes a signed-in user (set in Phase 2's callback). Without Phase 2, Phase 3 has no way to obtain a per-user OAuth token. |
| Phase 3 → Phase 4 | HARD | `GithubClient.for_repository(repo)` (Phase 4) needs a `repo.user` (Phase 1) and a `Repository` row that was created via the connect flow (Phase 3). The destroy ownership check (Phase 4) compares `repo.user` to `current_user` — both Phase 1. |
| Phase 1, 2, 3, 4 → Phase 5 | HARD | The end-to-end integration test in Phase 5 drives the full route surface built in Phases 1-4. |

## Dependency Diagram

```
Phase 1 ──→ Phase 2 ──→ Phase 3 ──→ Phase 5
   │           │           │
   └───────────┴───────────┴──→ Phase 4 ──┘
                                  │
                                  └────→ Phase 5
```

(All four prior phases feed into Phase 4; Phase 4 plus all the others
feed into Phase 5. The diagram simplifies to a chain when read in
execution order: 1 → 2 → 3 → 4 → 5.)

## Dependency Details

- **Phase 2 HARD-depends on Phase 1**: The callback upserts a `User`
  row. The migration for `users` ships in Phase 1, and the `User`
  model with encrypted `github_access_token` is the target of the
  upsert. The session is set via `session[:user_id] = user.id`; this
  relies on `current_user` (Phase 1) being readable from
  `ApplicationController`.
- **Phase 3 HARD-depends on Phase 2**: The connect flow's
  `Repositories::ConnectsController` uses `current_user` to fetch a
  per-user `Octokit::Client.new(access_token: current_user.github_access_token)`.
  The token is only set after a successful OmniAuth callback (Phase 2).
- **Phase 3 HARD-depends on Phase 1**: `Repository#user` is the
  association the connect flow sets via
  `Repository.find_or_create_by(user_id:, owner:, name:)`. The
  migration in Phase 1 makes the `user_id` column and the partial
  unique indexes possible.
- **Phase 4 HARD-depends on Phases 1, 2, 3**: `RepositoriesController#index`
  filters by `current_user.repositories`; without Phase 1's
  `current_user` helper, the controller has no scope to filter on.
  Without Phase 2's session, no user is signed in. Without Phase 3's
  connect flow, no per-user repositories exist (only the orphan
  env-token rows). `TriggerReviewJob`'s token resolution
  (`repo.user&.github_access_token || ENV["GITHUB_TOKEN"]`) needs the
  `Repository#user` association from Phase 1.
- **Phase 5 HARD-depends on Phases 1-4**: The end-to-end integration
  test drives the full route surface. `sign_in_as(users(:one))` uses
  the `User` fixture from Phase 1; the OAuth callback stub uses
  `OmniAuth.config.test_mode` from Phase 2; the connect POST uses
  the controller from Phase 3; the review trigger uses the scoped
  `PullRequestsController#create` and the token-aware
  `TriggerReviewJob` from Phase 4.

## Parallel Opportunities

None. Every phase is on the critical path. Phases 1-2 could in theory
be merged into a single "User + Auth" phase, but the file count would
exceed the 5-file comfort threshold and the test surface
(`User` model + encryption + `Repository` migration + partial-unique
indexes + `CurrentUser` concern + OmniAuth initializer + callback +
failure + 4 test files) would crowd a single Ralph iteration. Keep
them split.

## Execution Plan

Per the buck-workflow, each phase is a single Ralph mini-cycle:

1. `/b-build` against the phase file (or `/b-build-hard` if specified)
2. `/b-review` against the phase file
3. If `iterate-*.md` is produced, `/b-iterate`, then re-`/b-review`
4. `/b-save` to consolidate memory and update the subject's `index.md`
5. `/b-commit` to checkpoint durable state
6. `ralph_done` to advance to the next phase

**No phase currently requires `/b-build-hard`.** The closest contender
is Phase 3 (UI: `Repositories::ConnectsController` + view +
`GithubClient.for_user`) — but the design is bounded by the plan's
explicit interface, and the checkbox view is small. Phase 4 is the
largest file count but the changes are mechanical (scope filters +
ownership checks + test updates). If a phase surfaces architectural
ambiguity during review, escalate to `/b-build-hard` for that phase.

## Decision Points Closed in This Plan

The plan's `## Risks` section listed three open decisions. They are
closed here:

1. **Partial-unique index for `repositories` (Phase 1).** Use partial
   unique indexes — one for `user_id IS NULL` on `(owner, name)`, one
   for `user_id IS NOT NULL` on `(user_id, owner, name)`. The
   `where:` clause on `add_index` works in both SQLite and PostgreSQL.
   Drop the existing global unique index in the same migration.
2. **OmniAuth `request_phase` CSRF (Phase 2).** Add
   `omniauth-rails_csrf_protection` gem. The form-POST button in the
   layout is the protection surface. Cost: one extra gem; benefit:
   standard CSRF posture.
3. **Active Record encryption keys (Phase 1).** Let Rails 8
   auto-generate the encryption keys on first use. No credentials
   setup. The follow-up is to move them to credentials once production
   data exists; today's project has no production rows to encrypt.

## Notes for Future Agents

- **Baseline test count: 79 runs** (52 host + 27 engine), 0 failures.
  Confirmed with `bin/rails test test/ engines/harness/test/`. Phase 5
  target: ~95 runs.
- **DB engine: SQLite** (Rails 8 default). Partial unique indexes
  work via the `where:` clause on `add_index`. No `NULLS NOT
  DISTINCT` needed.
- **The harness engine is opaque to the host's `User` model.** The
  engine's `Harness::ApplicationController` does not see
  `current_user`. The new `current_user` is host-only. This is
  intentional — the engine has its own auth (`HARNESS_ADMIN_USER` /
  `HARNESS_ADMIN_PASSWORD`).
- **`GITHUB_TOKEN` env-var fallback is preserved.** When a
  `Repository` row has no `user_id` (orphan from the manual-trigger
  build), `TriggerReviewJob` falls back to `ENV["GITHUB_TOKEN"]`. This
  is non-breaking. The new per-user token wins for user-owned rows.
- **CSRF: `omniauth-rails_csrf_protection` requires a POST.** All
  `/auth/github` invocations must be form-POST, not GET links. The
  layout uses `button_to` (form-POST) for the sign-in button.
- **`SessionsController#destroy` is split across phases.** Phase 1
  creates the file with a stub that clears the session only. Phase 5
  beefs it up to also clear the encrypted token. The route
  `DELETE /auth/github` is added in Phase 5.
- **Octokit `repositories` pagination.** The connect page defaults to
  30 repos from `Octokit::Client#repositories`. For users with more,
  this is a known follow-up; the view notes the cap. Don't add
  pagination in any phase.
- **Out-of-scope reminders:** webhook installation, org-level
  connections, PR commenting, token refresh, multi-account per user,
  user invitation / signup, data migration of orphan `repositories`
  rows, harness engine auth, removing `GITHUB_TOKEN`. Do not pull
  any of these into a phase even if they seem easy — they are
  deferred by design.
