---
title: "GitHub OAuth — Phase 5: Disconnect + integration verification"
status: active
priority: high
created: 2026-06-13
updated: 2026-06-13
completed: null
related:
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect.md
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-5-disconnect-verify.md
  - config/routes.rb
  - app/controllers/sessions_controller.rb
  - app/views/layouts/application.html.erb
  - test/integration/github_oauth_flow_test.rb
  - test/controllers/sessions_controller_test.rb
  - test/integration/review_flow_test.rb
  - README.md
  - .context/memory/github-oauth-phasing-2026-06-13.md
  - .context/memory/index.md
depends_on: phase-1, phase-2, phase-3, phase-4
buck_hint: /b-build
difficulty: easy
---

# GitHub OAuth — Phase 5: Disconnect + integration verification

Phase 5 of 5. Closes the loop: `DELETE /auth/github` disconnect
endpoint that clears the encrypted access token and session but
preserves the `User` row; the end-to-end integration test
(sign in → connect repos → trigger review → sign out); the README
documents the new env vars and the flow; memory write-up.

**Depends on Phases 1-4** (HARD): the integration test drives the
full route surface built in all prior phases.

**Start command:** `/b-build` against
`.context/2026-06-13.github-oauth-connect/phase-5-disconnect-verify.md`

**Acceptance criteria summary:**
- `DELETE /auth/github` route + `SessionsController#destroy` upgrade.
- Layout's "Sign out" button.
- Full integration test passes.
- README "GitHub OAuth" section.
- Memory write-up.
- `bin/rails test` reaches ~100 runs.
