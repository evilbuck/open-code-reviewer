---
title: "GitHub OAuth — Phase 3: Connect flow (repos list + selection)"
status: completed
priority: high
created: 2026-06-13
updated: 2026-06-13
completed: 2026-06-13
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

COMPLETED 2026-06-13. All acceptance criteria met.

Phase 3 of 5. The first user-facing surface of the new OAuth flow:
a signed-in human visits `/repositories/connect`, sees the GitHub
repos they have access to (via
`Octokit::Client.new(access_token: current_user.github_access_token).repositories`),
multi-selects via checkboxes, and POSTs to idempotently create
`Repository` rows scoped to their `User`. The repositories index
shows a "Connect to GitHub" / "Connect more repos" link instead
of the old "Add repository" form.

**Post-commit refinement:** Pagination cap added (REPOS_LIMIT=300,
manual page walking instead of Octokit auto_paginate) to prevent
unbounded fetches for users with many repos. Test coverage expanded
to cover the capped-pagination path.
