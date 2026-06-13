---
status: active
date: 2026-06-13
subject: 2026-06-13.github-oauth-connect
topics: [rails, oauth, omniauth, github, multi-user, sessions, repositories, hotwire]
research: []
iterations: []
spec: []
memory: []
---

# Plan: GitHub OAuth connect + repo selection

## User Goal

A human (developer, code reviewer) can click **Connect to GitHub**,
complete GitHub's OAuth consent, see a list of repos they have access
to, multi-select the ones they want opencode-reviewer to watch, and
hit **Connect selected**. Those repos then show up in the manual
review trigger page (`/pull_requests`) and the existing
`TriggerReviewJob` can fetch diffs and post PR comments on the user's
behalf. Other humans on the same opencode-reviewer instance connect
their own GitHub identity and only see their own repos.

## Goal

Replace the manual `owner` + `name` text-field repository entry with a
GitHub-OAuth-driven flow, and convert the host app from a single-tenant
(env-var-token) architecture to a multi-user, session-based one — while
keeping every existing test green and the manual review flow working.

## Context used / assumptions

**User-provided context** (this turn):
- "Connect a github repository using the github oauth flow."
- "Connect to GitHub, then the interface fetches a list of repos that I
  can connect. Select the ones that I want to connect to opencode
  reviewer and click connect."
- Confirmed: **multi-user with sessions**, **OmniAuth github strategy**,
  **scopes `repo` + PR-comment + webhook admin** (the `repo` OAuth
  scope covers all three; see Out of scope for why we don't act on
  webhook admin yet).

**Session context**:
- Manual-trigger plan (`manual-trigger-build-2026-06-13.md`) shipped
  2026-06-13; 52 host + 27 engine tests pass.
- Host app has `BasicAuthProtected` concern (env-var HTTP basic,
  production-only). That coexists with the new OAuth flow: basic
  remains the production gate, OAuth is the GitHub identity.
- The harness engine has its **own** auth (`HARNESS_ADMIN_USER` /
  `HARNESS_ADMIN_PASSWORD`). Don't touch.
- Existing `GithubClient` already takes a `token:` kwarg, but
  `Octokit::Client.new` is currently constructed with `ENV["GITHUB_TOKEN"]`
  in `config/initializers/octokit.rb`. We will keep `GITHUB_TOKEN` as
  a fallback when a user is not connected, but the per-user token wins.
- `Repository` model is `belongs_to`-less; we will add `user_id` and a
  `default_branch` is already present.

**Code reading**: see `engines/harness/`, `app/`, `db/schema.rb`,
`test/` — all inspected for this plan. Key existing files:
- `app/services/github_client.rb` — accepts `token:` kwarg, no model
  dependency
- `app/controllers/repositories_controller.rb` — flat CRUD, no auth,
  no scoping
- `app/controllers/concerns/basic_auth_protected.rb` — production-only
  HTTP basic
- `app/controllers/pull_requests_controller.rb` — uses
  `GithubClient.new` (no user)
- `app/jobs/trigger_review_job.rb` — uses
  `GithubClient.new.pull_request(repo, ...)` (no user)
- `config/initializers/octokit.rb` — env-var token; will stay as
  fallback
- `Gemfile` — octokit 9.0, no omniauth; will add `omniauth` and
  `omniauth-github`

**Assumptions** (will be confirmed by tests, listed here for
transparency):
- `Rails.application.secret_key_base` is already configured (Rails 8
  defaults read from credentials).
- `encrypts` (Rails 7+ built-in ActiveRecord encryption) is available
  with `bin/rails db:encryption:init` having been run, OR we will
  generate the keys as part of this plan. Rails 8 auto-generates
  `active_record_encryption` keys on first encryption use; we will
  fall back to that.
- The single existing `GITHUB_TOKEN` env-var use case (no human
  connected) keeps working: when a repository is queried and
  `repo.user` is nil, fall back to `GithubClient.new` (env-token).
- Existing seeded/hand-added repositories (`repositories` rows without
  a `user_id`) become "orphaned." The migration leaves `user_id`
  nullable so old rows survive; the connect flow creates new repos
  scoped to the connecting user. A `data migration` is out of scope.

## Scope

In scope:
1. **`User` model** with `github_id` (unique), `github_login`,
   `name`, `email`, `avatar_url`, `encrypted_access_token` (via Rails
   `encrypts`), `encrypted_scope` (string of granted scopes),
   `connected_at`, timestamps.
2. **`repositories.user_id`** column (nullable) + index. Backwards
   compatible with the existing unique `(owner, name)` index — the
   same full_name can exist for two users.
3. **OmniAuth integration** — `omniauth` + `omniauth-github` gems, an
   initializer that wires `OmniAuth::Strategies::GitHub` with
   `client_id` / `client_secret` / `scope: "repo"` from credentials or
   env, and CSRF protection on the request phase via
   `OmniAuth.config.allowed_request_methods = %i[post]` (so a form
   POST is required to start the flow — safer than a plain GET link).
4. **Sessions** — `cookies.signed` session, with a `session[:user_id]`
   set on successful callback and cleared on disconnect.
   `ApplicationController#current_user` reads it and memoizes.
5. **`/auth/github` route** — POST endpoint that kicks off the
   OmniAuth request (the `omniauth-rails_csrf_protection` gem is the
   lightest way to do this; if we want to avoid the extra gem, we can
   do `omniauth.origin` + a `GET` link and accept the weaker CSRF
   posture; see Risks).
6. **`/auth/github/callback` route** — handled by a
   `Auth::CallbacksController#github` action that upserts the `User`
   row, stores the encrypted token + scopes, sets the session, and
   redirects to `omniauth.origin` (or `/repositories` if absent).
7. **`/auth/failure` route** — handled by an `Auth::FailuresController`
   that flashes a human-readable error and redirects to
   `/repositories`.
8. **`RepositoriesController#index`** — scoped to
   `current_user.repositories` (falls back to all repos for anonymous
   users in dev only; in production the BasicAuth gate ensures
   someone is "logged in" but they still need to have OAuthed).
9. **`/repositories/connect`** GET — fetches the current user's
   `Octokit::Client.new(access_token: current_user.access_token)`
   repos via `client.repositories` (default sort: recently updated),
   merges against `current_user.repositories` to mark which are
   already connected, and renders a checkbox form.
10. **`/repositories/connect`** POST — accepts an array of
    `{owner, name, default_branch}` triples and creates a
    `Repository` per row scoped to the current user, idempotently (use
    `find_or_create_by(user_id:, owner:, name:)`).
11. **Repositories index view** — replace the "Add repository" form link
    with a "Connect to GitHub" / "Connect more repos" button and a
    "Connected as @login" indicator.
12. **`PullRequestsController#index`** — scope to
    `current_user.repositories` (or all, in dev, when anonymous).
13. **`TriggerReviewJob`** — pass the repository's user (or fall back
    to env-var token) into `GithubClient.new(token: ...).pull_request(...)`.
14. **Disconnect** — `DELETE /auth/github` clears the session and the
    stored token (does NOT delete the user's rows — review history
    must survive).
15. **Tests** — model unit tests, controller tests, an integration
    test that drives OmniAuth through the full flow using
    `OmniAuth.config.test_mode = true` and `OmniAuth.config.mock_auth[:github]`.
16. **README** — document the new env vars (`GITHUB_CLIENT_ID`,
    `GITHUB_CLIENT_SECRET`) and the production OAuth callback URL.

## Out of scope

- **GitHub webhook installation** — the user requested `webhook` admin
  scope, but installing a webhook requires a separate GitHub App or a
  per-repo API call to `POST /repos/:owner/:name/hooks`. We will
  record the granted scopes on the `User` row so a future phase can
  act on them. No webhook is created in this plan.
- **Org-level connections** — `Octokit#organizations` + listing
  org-owned repos is a follow-up. We list repos the user can access
  (including org repos) via the default `client.repositories`, but
  there's no "Connect an org" UX.
- **PR commenting** — the user wants the scope, but posting review
  comments to PRs is a separate feature (the harness would need a new
  "post review" step, the job would need a "post back to PR" stage).
  Out of scope.
- **Background token refresh** — OAuth tokens for the GitHub OAuth App
  are long-lived (no expiry by default), so no refresh-token dance.
  The plan records `connected_at` so a future phase can warn on stale
  tokens.
- **Multi-account per user** — one GitHub identity per `User` row.
- **User invitation / signup** — there is no signup flow. The first
  time a human visits `/auth/github` they implicitly create their
  `User` row on the callback. There is no admin gate; if BasicAuth
  is on (production), the human is already pre-vetted by knowing the
  password.
- **Data migration of the orphan `repositories` rows** — the existing
  rows (no `user_id`) keep working with the env-var token path.
- **The harness engine's auth** — unchanged. The new `current_user`
  helper is host-only (`ApplicationController`); the engine's
  `Harness::ApplicationController` does not see it.
- **Removing the `GITHUB_TOKEN` env var** — keep as a fallback. When
  `repo.user` is nil, `GithubClient.new` reads `ENV["GITHUB_TOKEN"]`
  as today. When `repo.user` is present, the per-user token wins.

## Affected files

**New files:**
- `db/migrate/YYYYMMDDHHMMSS_create_users.rb`
- `db/migrate/YYYYMMDDHHMMSS_add_user_to_repositories.rb`
- `app/models/user.rb`
- `app/controllers/sessions_controller.rb` (create/destroy)
- `app/controllers/auth/callbacks_controller.rb`
- `app/controllers/auth/failures_controller.rb`
- `app/controllers/repositories/connects_controller.rb` (the
  `/repositories/connect` GET+POST, kept separate from
  `RepositoriesController` to keep it small and to make the route
  obvious)
- `app/views/sessions/` (new — no view needed actually, the
  controllers redirect; only flash messages)
- `app/views/repositories/connect.html.erb` (the selection form)
- `config/initializers/omniauth.rb` (strategy config)
- `test/models/user_test.rb`
- `test/integration/github_oauth_flow_test.rb`
- `test/controllers/repositories/connects_controller_test.rb`
- `test/controllers/sessions_controller_test.rb`

**Modified files:**
- `Gemfile` — add `omniauth` (~> 2.1) and `omniauth-github` (~> 2.0)
- `app/controllers/application_controller.rb` — include a
  `CurrentUser` concern that adds `current_user` / `signed_in?` /
  `require_github_identity!` (where the latter is a `before_action`
  for write paths).
- `app/controllers/repositories_controller.rb` — `index` filters by
  `current_user`; `new` / `create` are removed (replaced by the
  connect flow). `destroy` checks that the repo belongs to
  `current_user` (or the env-token fallback applies).
- `app/views/repositories/index.html.erb` — replace "Add repository"
  with "Connect to GitHub" / "Connect more repos"; show "Connected
  as @login" when signed in.
- `app/controllers/pull_requests_controller.rb` — `index` filters
  repos by `current_user` (with the dev-only anonymous fallback).
- `app/jobs/trigger_review_job.rb` — pass
  `repo.user&.github_access_token || ENV["GITHUB_TOKEN"]` into
  `GithubClient.new`.
- `app/services/github_client.rb` — minor: add a
  `GithubClient.for_repository(repo)` class method that picks the
  right token (user-token or env-fallback). The existing
  `GithubClient.new(token:)` constructor stays.
- `app/models/repository.rb` — add `belongs_to :user, optional: true`
  + `scope :for_user, ->(u) { u ? where(user_id: u.id) : none }`.
- `app/views/layouts/application.html.erb` — add a "Sign in with
  GitHub" / "Sign out" link in the nav.
- `config/routes.rb` — add the auth + connect routes.
- `config/credentials.yml.enc` — add `github:` (`client_id`,
  `client_secret`, `callback_url`) and `active_record_encryption:`
  keys (Rails 8 generates the latter on first use, but we'll
  pre-create them).
- `README.md` — document `GITHUB_CLIENT_ID` / `GITHUB_CLIENT_SECRET`
  / `GITHUB_OAUTH_CALLBACK_URL` env vars + the flow.

**Untouched:**
- `engines/harness/**` (the engine is opaque to the host's user
  model; harness runs already get token/cost/latency capture from
  the LLM call, which is independent of GitHub auth).
- `db/migrate/20260613000001_create_repositories.rb` and
  `db/migrate/20260613000002_create_reviews.rb` (existing
  migrations stay; we add a new migration for `user_id`).

## Implementation steps

This plan exceeds the 8-step / 5-file / multi-layer threshold and
spans DB + auth + UI + jobs. **Run `/skill:b-phase` to break it into
sequential Ralph-ready phases** before `/b-build`.

Sketch of the phase split (for `b-phase` to refine):

1. **Phase 1 — User model + session foundation** (medium)
   - `User` model with `encrypts :github_access_token`,
     `encrypts :github_scope`
   - `repositories.user_id` migration (nullable, indexed, but the
     unique `(owner, name)` index needs to be reconsidered — see
     Risks)
   - `CurrentUser` concern + `ApplicationController` integration
   - `SessionsController#destroy` (the create path is handled by
     OmniAuth callback, so we only need a destroy)
   - Unit tests for `User` and `current_user`

2. **Phase 2 — OmniAuth wiring + callback** (medium)
   - Add omniauth + omniauth-github to Gemfile, run `bundle install`
   - `config/initializers/omniauth.rb` — strategy config
   - `/auth/github` + `/auth/github/callback` + `/auth/failure`
     routes
   - `Auth::CallbacksController#github` — upsert user, set session,
     redirect
   - `Auth::FailuresController#failure` — flash + redirect
   - Add a `Sign in with GitHub` form-POST button to the layout nav
   - Integration test using `OmniAuth.config.test_mode`

3. **Phase 3 — Connect flow (repos list + selection)** (medium)
   - `Repositories::ConnectsController` (GET + POST)
   - `Octokit::Client` wrap (`GithubClient.for_user(user)`)
   - `views/repositories/connect.html.erb` — checkbox list, with
     already-connected repos pre-checked
   - Replace `/repositories` index "Add repository" link with
     "Connect to GitHub" / "Connect more repos"
   - Add `Connected as @login` indicator
   - Tests for both controller actions

4. **Phase 4 — Scope existing flows to current_user** (medium)
   - `RepositoriesController#index` filters by current_user
   - `PullRequestsController#index` filters by current_user
   - `RepositoriesController#destroy` ownership check
   - `TriggerReviewJob` token resolution (user token, env fallback)
   - `GithubClient.for_repository(repo)` helper
   - Update existing controller tests for the new scope

5. **Phase 5 — Disconnect + integration verification** (easy)
   - `SessionsController#destroy` actually clears the encrypted
     token (not just the session)
   - Add `Disconnected` flash
   - End-to-end integration test:
     sign in → connect repos → trigger review flow → see reviews
   - `bin/rails test` is green (target: 79 → ~95 tests)
   - Update `README.md` with the new env vars and the flow diagram
   - Memory write-up via `/b-save`

## Verification

Per phase, the test suite grows. The final state must satisfy:

- **`bin/rails test`** — green; target ≥ 95 runs (52 host + 27 engine
  + ≥ 16 new). Zero regressions in existing tests (some existing
  `RepositoriesControllerTest` cases will need updating to drive
  through the OAuth stub instead of the manual create).
- **Model coverage** — `User` validations, encryption round-trip,
  `Repository#for_user` scope, `Repository#user` association.
- **Controller coverage** — `Auth::CallbacksController` upsert on
  existing `User` (login changes), new-user creation, missing
  `credentials` handling, `failure` path. `SessionsController`
  destroy. `Repositories::ConnectsController` GET (list rendering)
  + POST (multi-select persistence + idempotency).
- **Integration coverage** — full flow:
  1. Visitor lands on `/repositories` (no `current_user`)
  2. Clicks "Connect to GitHub" → OmniAuth mock returns
     `mock_auth[:github]` payload
  3. Callback persists `User` + token, sets session
  4. Visitor sees the GitHub repos list (mocked Octokit), selects 2
  5. POST creates 2 `Repository` rows scoped to the user
  6. Visitor visits `/pull_requests`, sees the 2 repos
  7. Visitor clicks "Review" on a PR → `TriggerReviewJob` runs
     using the user's token
- **Manual smoke** — `bin/rails server` in dev:
  - Visit `/repositories` — see "Connect to GitHub"
  - With `GITHUB_CLIENT_ID` set, click → real OAuth dance
  - Land on `/repositories/connect` — see the user's real repos
  - Select 2 → POST → redirected to `/repositories` with 2 rows
  - Sign out → token cleared, `User.github_access_token` is `nil`
- **Security**:
  - `User#github_access_token` is encrypted at rest (raw column
    holds ciphertext). `Rails.application.config.filter_parameters`
    already filters `:token`; we add `:github_access_token` to be
    explicit.
  - CSRF: OmniAuth strategy uses POST with a CSRF token (via
    `omniauth-rails_csrf_protection`).
  - State param: OmniAuth sets `omniauth.origin` to the page that
    initiated the flow; the callback honors it.
  - The basic-auth gate still runs before any of this in production;
    unauthenticated humans can't trigger OAuth without the prod
    credentials.

## Risks

- **Unique `(owner, name)` index on `repositories`.** The current
  unique constraint means two users can't both have `acme/widget`
  registered. Multi-user with shared names needs the uniqueness
  extended to `(user_id, owner, name)` (where `user_id IS NULL` rows
  all share a logical bucket). Migration plan: drop the existing
  unique index, add a new unique index
  `(user_id, owner, name)` with `NULLS NOT DISTINCT` (SQLite 3.x
  supports this via `WHERE user_id IS NOT NULL` partial-unique, or
  Postgres-style `NULLS NOT DISTINCT`). **Decision needed in Phase
  1**: SQLite vs partial unique. The simplest correct answer is:
  - For `user_id NOT NULL`: unique `(user_id, owner, name)`
  - For `user_id IS NULL`: unique `(owner, name)` (the orphan case
    — only one orphan per full_name)
  Use a Rails migration that creates the partial indexes
  accordingly. SQLite 3.8+ supports partial unique indexes
  (`add_index :repositories, %i[owner name], unique: true, where:
  "user_id IS NULL"`) and PostgreSQL supports
  `add_index :repositories, %i[user_id owner name], unique: true,
  where: "user_id IS NOT NULL"`. Both work; verify against the
  production DB.
- **OmniAuth `request_phase` CSRF.** A plain GET link to
  `/auth/github` is a CSRF vector (an attacker can trick a logged-in
  user's browser into starting the OAuth flow). The standard fix is
  `omniauth-rails_csrf_protection` which forces a POST with a CSRF
  token. **Decision needed in Phase 2**: add the gem (one extra
  gem, one line in the form) or accept the weaker posture (the
  impact is bounded — at worst the attacker kicks off an OAuth
  flow the victim has to complete, no data leaks). Recommend
  adding the gem; it's 1 line and well-trodden.
- **Active Record encryption keys.** Rails 7+ encryption needs three
  keys (`primary_key`, `deterministic_key`, `key_derivation_salt`).
  Rails 8 auto-generates them on first use if absent. **Decision
  needed in Phase 1**: pre-create via `bin/rails db:encryption:init`
  and store in credentials, OR let Rails auto-generate and lose
  the ability to decrypt old rows on key rotation. The project has
  no production data yet, so auto-generate is fine for now; mark
  the follow-up to move them to credentials.
- **Existing tests assume no auth.** Several existing tests
  (`repositories_controller_test.rb`, `pull_requests_controller_test.rb`,
  `github_client_test.rb`, the integration test) construct
  `Repository` rows directly and don't sign in. After Phase 4
  those tests will hit `current_user` and find `nil`. The fix is
  to add a `setup { sign_in_as(users(:one)) }` (or equivalent) to
  the affected tests, or a `test_helper` helper that stubs
  `current_user`. Plan for ~5 test-file edits.
- **Octokit rate limits in the connect page.** `client.repositories`
  defaults to 30 results, paginated. For a user with hundreds of
  repos, we'd want to page through or use `affiliation: "owner"`.
  For a first version, default pagination is fine; add a note
  about the cap in the view.
- **Existing `GITHUB_TOKEN` env-var callers.** `TriggerReviewJob` and
  `PullRequestsController` will both go through
  `GithubClient.for_repository(repo)`. If a repository has no
  `user_id` (legacy row), it falls back to `ENV["GITHUB_TOKEN"]`,
  preserving current behavior. This is a non-breaking migration.
