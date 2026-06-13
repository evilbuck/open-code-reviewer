status: completed
completed_at: 2026-06-13
date: 2026-06-13
subject: 2026-06-13.github-oauth-connect
memory:
  - memory/github-oauth-flow-b-save-2026-06-13.md
  - memory/github-oauth-callback-encryption-failure-2026-06-13.md
  - memory/github-oauth-callback-encryption-fixed-2026-06-13.md
  - memory/github-oauth-click-fix-2026-06-13.md
  - memory/github-oauth-all-phases-complete-2026-06-13.md
---

# Subject: GitHub OAuth + repo connection

Add a "Connect to GitHub" flow so each human user can OAuth into GitHub,
fetch their repo list, and select which repos to register with
opencode-reviewer for code reviews.

## Confirmed design

- **Multi-user with sessions** — full `User` model + cookie sessions +
  per-user `Repository` ownership. Each human connects their own GitHub
  identity; PR listings and review triggers are scoped per user.
- **OmniAuth github strategy** — `omniauth` + `omniauth-github` gems.
  Standard Rails pattern, no hand-rolled state machine.
- **Scopes** — `repo` (full read + PR write). The `repo` OAuth scope
  already covers PR commenting and webhook management; no separate
  webhook scope exists for OAuth apps. (Webhook install is out of scope
  for this plan — see Out of scope.)

## Phased plan (2026-06-13)

Source plan: [plan-github-oauth-connect.md](plan-github-oauth-connect.md).
Phase overview: [plan-github-oauth-connect-phases.md](plan-github-oauth-connect-phases.md).
Five sequential phases; every phase is HARD-dependent on the prior.

| # | Phase | Difficulty | Status |
|---|-------|------------|--------|
| 3 | Connect flow (repos list + selection) | medium | completed |
| 4 | Scope existing flows to current_user | medium | completed |
| 5 | Disconnect + integration verification | easy | completed |

Phase files: [phase-1](phase-1-user-foundation.md), [phase-2](phase-2-omniauth-wiring.md),
[phase-3](phase-3-connect-flow.md), [phase-4](phase-4-scope-existing.md),
[phase-5](phase-5-disconnect-verify.md).

**Decisions closed by the phasing pass** (from the plan's `## Risks`):
- Partial unique indexes for `repositories` (`user_id IS NULL` vs
  `user_id IS NOT NULL`) — Phase 1.
- `omniauth-rails_csrf_protection` gem — Phase 2.
- Rails 8 AR-encryption key auto-generation (no credentials setup) —
  Phase 1; follow-up to move keys to credentials.

## Open questions

None blocking. The "disconnect" UX, the migration of the existing
`GITHUB_TOKEN` env-var usage, and the per-user `TriggerReviewJob`
fallback are all settled to defensible defaults in the plan.

## Follow-ups (out of scope, deferred)

- Connect-page pagination (default 30-repo cap).
- Webhook installation via `POST /repos/:owner/:name/hooks`.
- PR commenting (new harness workflow step).
- Org-level connections (`Octokit#organizations`).
- Move AR encryption keys from auto-generation to credentials.
