---
title: "GitHub OAuth — Phase 1: User model + session foundation"
status: active
priority: high
created: 2026-06-13
updated: 2026-06-13
completed: null
related:
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-1-user-foundation.md
  - db/migrate/20260613000003_create_users.rb
  - db/migrate/20260613000004_add_user_to_repositories.rb
  - app/models/user.rb
  - app/models/repository.rb
  - app/controllers/concerns/current_user.rb
  - app/controllers/application_controller.rb
  - app/controllers/sessions_controller.rb
  - test/models/user_test.rb
  - test/models/repository_test.rb
  - test/fixtures/users.yml
buck_hint: /b-build
difficulty: medium
---

# GitHub OAuth — Phase 1: User model + session foundation

Phase 1 of 5 in the GitHub OAuth + repo connection plan. Lays the
data + session substrate that all later phases depend on: a `User`
model with encrypted GitHub token storage, the
`repositories.user_id` FK with partial unique indexes, the
`current_user` session helper, and a stub `SessionsController#destroy`.

**Start command:** `/b-build` against
`.context/2026-06-13.github-oauth-connect/phase-1-user-foundation.md`

**Decisions closed in this phase** (from the plan's `## Risks`):
- Partial unique indexes for `repositories` (one for `user_id IS NULL`,
  one for `user_id IS NOT NULL`).
- Rails 8 AR-encryption key auto-generation (no credentials setup).
  Follow-up: move keys to credentials once production data exists.

**Acceptance criteria** are the phase file's frontmatter
`acceptance_criteria` block. Summary:
- `bin/rails db:migrate` creates the `users` table and adds
  `repositories.user_id` FK with partial unique indexes.
- `bin/rails db:rollback STEP=2` reverses cleanly.
- `User` model encrypts `github_access_token` and `github_scope`.
- `Repository` model adds `belongs_to :user, optional: true` and
  `scope :for_user`.
- `current_user` resolves from `session[:user_id]`.
- `bin/rails test` stays green (79 baseline preserved).
