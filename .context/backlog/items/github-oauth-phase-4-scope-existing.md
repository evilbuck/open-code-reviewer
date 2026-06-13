---
title: "GitHub OAuth — Phase 4: Scope existing flows to current_user"
status: active
priority: high
created: 2026-06-13
updated: 2026-06-13
completed: null
related:
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-4-scope-existing.md
  - app/controllers/repositories_controller.rb
  - app/controllers/pull_requests_controller.rb
  - app/jobs/trigger_review_job.rb
  - app/services/github_client.rb
  - test/test_helper.rb
  - test/controllers/repositories_controller_test.rb
  - test/controllers/pull_requests_controller_test.rb
  - test/jobs/trigger_review_job_test.rb
  - test/integration/review_flow_test.rb
depends_on: phase-1, phase-2, phase-3
buck_hint: /b-build
difficulty: medium
---

# GitHub OAuth — Phase 4: Scope existing flows to current_user

Phase 4 of 5. Scopes the existing flows to `current_user`:
`RepositoriesController#index` and `PullRequestsController#index`
filter by `current_user.repositories`; `RepositoriesController#destroy`
ownership-checks; `TriggerReviewJob` uses
`GithubClient.for_repository(repo)` (per-user token, env-token
fallback for orphans). The existing controller / job / integration
tests are updated to drive through the new auth model with a
`sign_in_as(users(:one))` helper.

**Depends on Phases 1, 2, 3** (HARD): the controllers need the
`current_user` helper (Phase 1), the OAuth session (Phase 2), and
the connect flow's per-user `Repository` rows (Phase 3).

**Start command:** `/b-build` against
`.context/2026-06-13.github-oauth-connect/phase-4-scope-existing.md`

**Acceptance criteria summary:**
- `RepositoriesController#index` / `destroy` scoped.
- `PullRequestsController` uses `GithubClient.for_repository`.
- `TriggerReviewJob` uses `GithubClient.for_repository`.
- `sign_in_as(user)` test helper added.
- Existing tests pass with the new auth model.
- `bin/rails test` stays green.
