---
title: "GitHub OAuth — Phase 2: OmniAuth wiring + callback"
status: completed
priority: high
created: 2026-06-13
updated: 2026-06-13
completed: 2026-06-13
related:
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-2-omniauth-wiring.md
  - Gemfile
  - config/initializers/omniauth.rb
  - config/initializers/filter_parameter_logging.rb
  - config/routes.rb
  - app/controllers/auth/callbacks_controller.rb
  - app/controllers/auth/failures_controller.rb
  - app/views/layouts/application.html.erb
  - test/controllers/auth/callbacks_controller_test.rb
  - test/integration/github_oauth_flow_test.rb
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-2-omniauth-wiring.md
  - Gemfile
  - config/initializers/omniauth.rb
  - config/initializers/filter_parameter_logging.rb
  - config/routes.rb
  - app/controllers/auth/callbacks_controller.rb
  - app/controllers/auth/failures_controller.rb
  - app/views/layouts/application.html.erb
  - test/controllers/auth/callbacks_controller_test.rb
  - test/integration/github_oauth_flow_test.rb
depends_on: phase-1
buck_hint: /b-build
difficulty: medium
---

# GitHub OAuth — Phase 2: OmniAuth wiring + callback

Phase 2 of 5. Wires the OmniAuth flow: adds the `omniauth`,
`omniauth-github`, and `omniauth-rails_csrf_protection` gems; the
`Auth::CallbacksController` that upserts the `User` row and sets
the session; the `Auth::FailuresController` for the failure path;
and the layout's `Sign in with GitHub` form-POST button.

**Depends on Phase 1** (HARD): the callback writes a `User` row.

**Start command:** `/b-build` against
`.context/2026-06-13.github-oauth-connect/phase-2-omniauth-wiring.md`

**Decision closed in this phase** (from the plan's `## Risks`):
- `omniauth-rails_csrf_protection` gem is added; the layout's
  sign-in button is `button_to` (form-POST), not `link_to` (GET).

**Acceptance criteria summary:**
- Gems resolve; initializer boots.
- OmniAuth routes registered (`POST /auth/github`, etc.).
- `Auth::CallbacksController#github` upserts a User + sets session.
- `Auth::FailuresController#failure` flashes a human-readable error.
- Layout has a sign-in form-POST button.
- `bin/rails test` stays green (Phase 1's 79 baseline preserved).
