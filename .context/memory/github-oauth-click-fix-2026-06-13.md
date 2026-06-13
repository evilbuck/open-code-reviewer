---
date: 2026-06-13
domains:
  - auth
  - testing
  - docs
topics:
  - github-oauth
  - omniauth
  - turbo
  - cors
related:
  - .context/2026-06-13.github-oauth-connect/research-oauth-click-diagnosis.md
  - .context/backlog/items/github-oauth-phase-2-omniauth-wiring.md
priority: high
status: completed
subject: 2026-06-13.github-oauth-connect
artifacts:
  - app/views/layouts/application.html.erb
  - config/initializers/omniauth.rb
  - .context/2026-06-13.github-oauth-connect/research-oauth-click-diagnosis.md
---

## Summary

Diagnosed the local OAuth click bug on `/repositories` and applied the fix.

## Findings

- OmniAuth request phase was healthy: `POST /auth/github` returned `302` to GitHub.
- The visible failure was client-side: Turbo intercepted the sign-in `button_to` form and submitted OAuth start via `fetch`.
- The redirected cross-origin `fetch` to `github.com/login/oauth/authorize` failed under CORS, so the page stayed on `/repositories` and looked inert.

## Changes

- Updated `app/views/layouts/application.html.erb` to disable Turbo on the GitHub sign-in form with `form: { data: { turbo: false } }`.
- Removed temporary OmniAuth debug instrumentation from `config/initializers/omniauth.rb`.
- Wrote durable diagnosis note in `.context/2026-06-13.github-oauth-connect/research-oauth-click-diagnosis.md`.

## Verification

- Browser verification: clicking `Sign in with GitHub` now navigates to GitHub login (`https://github.com/login?...`) with no console errors.
- Targeted tests:
  - `bin/rails test test/integration/github_oauth_flow_test.rb test/controllers/repositories_controller_test.rb`
  - Result: `6 runs, 27 assertions, 0 failures, 0 errors, 0 skips`

## Follow-up

- Phase 2 backlog item can be marked completed once broader phase bookkeeping is updated.
