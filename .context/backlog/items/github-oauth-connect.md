---
title: GitHub OAuth + repo connection (parent — superseded by 5 phase items)
status: completed
priority: high
created: 2026-06-13
updated: 2026-06-13
completed: 2026-06-13
related:
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-1-user-foundation.md
  - .context/2026-06-13.github-oauth-connect/phase-2-omniauth-wiring.md
  - .context/2026-06-13.github-oauth-connect/phase-3-connect-flow.md
  - .context/2026-06-13.github-oauth-connect/phase-4-scope-existing.md
  - .context/2026-06-13.github-oauth-connect/phase-5-disconnect-verify.md
superseded_by: items/github-oauth-phase-1-user-foundation.md
---

# GitHub OAuth + repo connection

Replace the manual `owner` + `name` text-field repository entry with a
GitHub-OAuth-driven connect flow. Multi-user with sessions, OmniAuth
github strategy, `repo` OAuth scope. Plan is in
`.context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md`.


**SUPERSEDED 2026-06-13** by 5 phase items:

- [Phase 1](github-oauth-phase-1-user-foundation.md) — User model + session foundation
- [Phase 2](github-oauth-phase-2-omniauth-wiring.md) — OmniAuth wiring + callback
- [Phase 3](github-oauth-phase-3-connect-flow.md) — Connect flow
- [Phase 4](github-oauth-phase-4-scope-existing.md) — Scope existing flows
- [Phase 5](github-oauth-phase-5-disconnect-verify.md) — Disconnect + integration verify

Decisions deferred to b-phase have been resolved in the phases:
- Partial-unique index → Phase 1 (partial indexes on `(owner, name)` where `user_id IS NULL` and on `(user_id, owner, name)` where `user_id IS NOT NULL`).
- `omniauth-rails_csrf_protection` gem → Phase 2 (added).
- ActiveRecord encryption keys → Phase 1 (Rails 8 auto-generates; follow-up to move into credentials).
