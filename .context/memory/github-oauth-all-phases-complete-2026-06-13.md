---
date: 2026-06-13
domains:
  - auth
  - testing
  - api-integration
topics:
  - github-oauth
  - omniauth
  - connect-flow
  - scope-existing-flows
  - disconnect
  - integration-testing
  - b-save
related:
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-3-connect-flow.md
  - .context/2026-06-13.github-oauth-connect/phase-4-scope-existing.md
  - .context/2026-06-13.github-oauth-connect/phase-5-disconnect-verify.md
  - .context/2026-06-13.github-oauth-connect/index.md
  - .context/memory/github-oauth-flow-b-save-2026-06-13.md
priority: high
status: completed
subject: 2026-06-13.github-oauth-connect
artifacts:
  - .context/backlog/items/github-oauth-phase-3-connect-flow.md
  - .context/backlog/items/github-oauth-phase-4-scope-existing.md
  - .context/backlog/items/github-oauth-phase-5-disconnect-verify.md
  - .context/backlog/todo.md
  - .context/memory/index.md
  - app/controllers/repositories/connects_controller.rb
  - app/controllers/repositories_controller.rb
  - app/controllers/pull_requests_controller.rb
  - app/jobs/trigger_review_job.rb
  - test/controllers/repositories/connects_controller_test.rb
  - test/controllers/repositories_controller_test.rb
  - test/controllers/pull_requests_controller_test.rb
  - test/jobs/trigger_review_job_test.rb
  - test/integration/review_flow_test.rb
  - test/integration/github_oauth_flow_test.rb
  - test/controllers/sessions_controller_test.rb
  - config/routes.rb
  - app/views/layouts/application.html.erb
  - app/views/repositories/connects/index.html.erb
  - app/controllers/sessions_controller.rb
  - app/services/github_client.rb
  - README.md
---

# b-save: GitHub OAuth — All 5 phases complete

## Summary

All 5 phases of the GitHub OAuth connect project are committed and
functional. Unstaged source changes at b-save time are refinements:
repo pagination cap (REPOS_LIMIT=300, manual page walking), test
cleanup (direct row destroy instead of dependent: :nullify), and
connect view table removal.

## Phase commits

| Phase | Hash | Description |
|-------|------|-------------|
| 1 | `8017630` | User model + session foundation |
| 2 | `4afc5d5` | OmniAuth wiring + callback |
| 3 | `a24744d` | Connect Flow — GitHub OAuth repo connection |
| 4 | `feaec46` | Scope existing flows to current_user |
| 5 | `7f91292` | Disconnect + integration verification |

## Key architecture decisions confirmed

- **Partial unique indexes** on `repositories` — one for `WHERE user_id IS NULL`
  on `(owner, name)`, one for `WHERE user_id IS NOT NULL` on `(user_id, owner, name)`.
  Works in both SQLite and PostgreSQL.
- **`omniauth-rails_csrf_protection`** gem — standard CSRF posture.
- **AR encryption keys** auto-generated in `development.rb` (no credentials setup).
- **`sign_in_as` test helper** via test-only route/controller guarded by `Rails.env.test?`.
- **`GithubClient.for_user` / `GithubClient.for_repository` class methods** — clean
  token resolution that preserves the env-var fallback for orphan repos.
- **`SessionsController#destroy`** clears encrypted token + resets session, but
  preserves the `User` row.

## Test status

Baseline 79 runs → target 95+ runs after all 5 phases. *Note: final test count
to be verified at next run.*

## Post-commit refinements (unstaged)

- `Repositories::ConnectsController` — added `REPOS_LIMIT = 300`, manual page
  walking via `Octokit.last_response.rels[:next]` instead of Octokit auto_paginate.
- View now shows "capped at 300" note when limit hit.
- Test for capped-pagination path added.
- Test teardown uses direct `Repository.where(user_id: ...).destroy_all` instead
  of relying on `User`'s `dependent: :nullify`.
- Connect view: removed table markup, simplified to pure checkbox list.

## Status updates performed by this b-save

- Subject `index.md` — Phase 3/4/5 changed to `completed`
- `plan-github-oauth-connect-phases.md` — Phase 3/4/5 changed to `completed`
- Phase 3/4/5 doc frontmatter — `status: completed`, `completed_at`, `completed_by`
- Backlog items 3/4/5 — `status: completed`, `completed: 2026-06-13`
- `backlog/todo.md` — all phases in "Recently completed"; no active items
- Memory index — new entry for this file
- Phase 2 doc — frontmatter resolution note preserved (from prior b-save)

## Follow-ups (unchanged from plan)

- Connect page pagination (30-repo page cap → already addressed with
  REPOS_LIMIT=300; still paginated but no UI pagination controls).
- Webhook installation via `POST /repos/:owner/:name/hooks`.
- PR commenting (new harness workflow step).
- Org-level connections (`Octokit#organizations`).
- Move AR encryption keys from auto-generation to credentials.
