---
title: "GitHub OAuth — Phase 3: Connect flow (repos list + selection)"
status: active
priority: high
created: 2026-06-13
updated: 2026-06-13
completed: null
related:
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-3-connect-flow.md
  - app/controllers/repositories/connects_controller.rb
  - app/views/repositories/connect.html.erb
  - app/services/github_client.rb
  - app/views/repositories/index.html.erb
  - test/controllers/repositories/connects_controller_test.rb
  - test/services/github_client_test.rb
  - test/controllers/repositories_controller_test.rb
depends_on: phase-1, phase-2
buck_hint: /b-build
difficulty: medium
---

# GitHub OAuth — Phase 3: Connect flow (repos list + selection)

Phase 3 of 5. The first user-facing surface of the new OAuth flow:
a signed-in human visits `/repositories/connect`, sees the GitHub
repos they have access to (via
`Octokit::Client.new(access_token: current_user.github_access_token).repositories`),
multi-selects via checkboxes, and POSTs to idempotently create
`Repository` rows scoped to their `User`. The repositories index
shows a "Connect to GitHub" / "Connect more repos" link instead
of the old "Add repository" form.

**Depends on Phases 1 and 2** (HARD): the controller needs the
`User` model (Phase 1) and the OAuth-callback-populated session
(Phase 2).

**Start command:** `/b-build` against
`.context/2026-06-13.github-oauth-connect/phase-3-connect-flow.md`

**Acceptance criteria summary:**
- `Repositories::ConnectsController` with `index` + `create`.
- `app/views/repositories/connect.html.erb` checkbox form.
- `GithubClient.for_user` + `GithubClient.for_repository` helpers.
- Repositories index shows the connect link.
- Tests for all controller actions + service helpers.
- `bin/rails test` stays green.
