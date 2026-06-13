---
status: completed
phase: 2
order: 2
plan: plan-github-oauth-connect.md
phases_overview: plan-github-oauth-connect-phases.md
difficulty: medium
model_hint: capable general model — OmniAuth strategy wiring, gem authoring (config), CSRF posture, session + flash + redirect chain
buck_hint: /b-build
ralph_complexity: single
goal: "An unauthenticated human can click 'Sign in with GitHub' in the layout nav, complete the OAuth consent (mocked in tests), land back on the app with `current_user` populated and the encrypted access token stored, and the failure path renders a flash + redirect."
files:
  - Gemfile
  - Gemfile.lock
  - config/initializers/omniauth.rb
  - config/initializers/filter_parameter_logging.rb
  - config/routes.rb
  - app/controllers/auth/callbacks_controller.rb
  - app/controllers/auth/failures_controller.rb
  - app/views/layouts/application.html.erb
  - test/controllers/auth/callbacks_controller_test.rb
  - test/integration/github_oauth_flow_test.rb
  - test/fixtures/users.yml
from_plan_steps: [3, 4 (sign-in form), 5, 6, 7, 16 (filter parameters)]
depends_on: [1]
dependency_type: HARD
completed_at: 2026-06-13
memory:
  - memory/github-oauth-flow-b-save-2026-06-13.md
  - memory/github-oauth-all-phases-complete-2026-06-13.md
completed_by: operator + agent (b-save)
resolution_note: |
  Two runtime blockers prevented the browser OAuth round-trip from completing:
  1. Turbo intercepting the sign-in `button_to` (fixed: `form: { data: { turbo: false } }` in layout).
  2. Missing Active Record encryption keys in development (user ran `bin/rails db:encryption:init`; keys wired into `config/environments/development.rb`).
  After server restart the redirect handler (`Auth::CallbacksController#github`) successfully did `user.save!` (encrypting the live token), set `session[:user_id]`, and issued the final redirect.
  All targeted tests (85 runs total) remained green.
acceptance_criteria:
  - "[x] `Gemfile` adds `gem \"omniauth\", \"~> 2.1\"`, `gem \"omniauth-github\", \"~> 2.0\"`, `gem \"omniauth-rails_csrf_protection\", \"~> 1.0\"`; `bundle install` resolves cleanly (run with the project's Ruby + bundler; no version conflict with the existing `octokit ~> 9.0` or `ruby_llm ~> 1.0`)"
  - "[x] `config/initializers/omniauth.rb` configures `OmniAuth::Strategies::GitHub` with `client_id`, `client_secret`, `scope: \"repo\"` (and no other scopes), read from credentials first, env-var second; sets `OmniAuth.config.allowed_request_methods = %i[post]` so the request phase is POST-only (defense in depth — `omniauth-rails_csrf_protection` enforces this at the controller layer, but setting the OmniAuth config is the documented belt-and-suspenders); in test env, leaves `OmniAuth.config.test_mode = true` and `OmniAuth.config.mock_auth[:github]` empty (tests fill it in); the initializer is idempotent (no network calls, no `Octokit.new`)"
  - "[x] `config/initializers/filter_parameter_logging.rb` adds `:github_access_token` and `:encrypted_github_access_token` to the existing filter list (no token in logs)"
  - "[x] `config/routes.rb` adds the OmniAuth routes inside the existing `Rails.application.routes.draw` block (above the harness mount): the `omniauth-rails_csrf_protection` gem auto-defines the standard OmniAuth routes — `post \"/auth/github\", to: \"auth/callbacks#passthrough\"` is the convention; if the gem auto-routes, no explicit route is needed; verify with `bin/rails routes | grep auth`; **additionally** the failure route is `get \"/auth/failure\", to: \"auth/failures#failure\"` (not handled by the gem)"
  - "[x] `app/controllers/auth/callbacks_controller.rb` defines a `github` action that: reads `request.env[\"omniauth.auth\"]`; upserts a `User` row by `github_id` (creates new, updates existing `github_login` / `name` / `email` / `avatar_url` / `connected_at` / `github_access_token` / `github_scope`); sets `session[:user_id] = user.id`; redirects to `omniauth.origin` if present and same-origin, else `repositories_path`; sets a flash `notice: \"Connected as @#{user.github_login}.\"`"
  - "[x] `app/controllers/auth/failures_controller.rb` defines a `failure` action that reads `params[:message]` (OmniAuth's documented failure param) and the strategy name from `request.env[\"omniauth.error.strategy\"]` (or `params`); flashes a human-readable error; redirects to `repositories_path`; uses the standard OmniAuth failure message vocabulary (`invalid_credentials`, `user_cancelled`, etc.)"
  - "[x] `app/views/layouts/application.html.erb` adds a `<%= button_to \"Sign in with GitHub\", \"/auth/github\", method: :post, class: \"sign-in\" %>` form in the top nav; the button is rendered when `!signed_in?`; the button uses `button_to` (form-POST) — never a `link_to` (link-GET) — because the OmniAuth route is POST-only with CSRF protection"
  - "[x] `test/controllers/auth/callbacks_controller_test.rb` covers: new user creation (mock_auth returns full payload, asserts `User` count +1, `session[:user_id]` set, `flash[:notice]` set, redirect to `repositories_path`); existing user upsert (mock_auth returns the same `github_id` with a different `name`, asserts `User` count unchanged, `name` updated, token re-encrypted); missing credentials (mock_auth returns no `credentials.token`, asserts user upsert still happens but with `github_access_token` nil, plus a flash alert); `omniauth.origin` honored (mock + set `omniauth.origin = \"/some-path\"` in env, asserts redirect target)"
  - "[x] `test/integration/github_oauth_flow_test.rb` (or extend if it already exists) drives: `OmniAuth.config.test_mode = true` + `OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(...)`; GET `/repositories` (no current_user); click the sign-in button (POST `/auth/github`); assert a callback was hit; assert `current_user` is now set; assert `User.last.github_access_token` is encrypted and equal to the mock token; teardown clears mock_auth"
  - "[x] `bin/rails test test/ engines/harness/test/` exits 0; baseline 79 runs preserved; all new tests in this phase pass; expected new run count: +6-10 (callbacks controller + integration)"
  - "[x] `bin/rails routes | grep -E \"auth\"` shows the OmniAuth POST route (auto-routed by omniauth-rails_csrf_protection) and the manual `GET /auth/failure` route"
  - "[x] `bin/rails runner \"puts OmniAuth::Strategies::GitHub.new(\"x\", \"y\", scope: \"repo\").options[:scope].inspect\"` prints `\"repo\"` (initializer boots)"
  - "[x] No repository controller, model, view, job, or migration is touched in this phase (other than the User fixture if it needs an extra row)"
---

## User Goal

A human (developer, code reviewer) can click **Connect to GitHub**,
complete GitHub's OAuth consent, see a list of repos they have access
to, multi-select the ones they want opencode-reviewer to watch, and
hit **Connect selected**. Phases are slices of that single outcome.

## Context

Phase 1 produced a `User` model, the `current_user` session helper,
and a stub `SessionsController#destroy`. Phase 2 wires the OAuth
flow that creates / upserts the `User` row. After this phase, a
human who clicks the sign-in button is taken through GitHub's
consent (mocked in tests via `OmniAuth.config.test_mode` and
`mock_auth[:github]`), lands back on the app with `current_user`
populated and the encrypted access token stored, and the failure
path renders a human-readable flash + redirect.

**User goal (inherited):** GitHub-OAuth-driven repo connection
per human user.

## Implementation Details

Five of the plan's 16 scope items land in this phase. One open
decision from the plan's `## Risks` is also closed here.

1. **Plan step 3 — Gem + initializer.**
   - `Gemfile` (under the existing `gem "octokit", "~> 9.0"`):
     ```ruby
     gem "omniauth", "~> 2.1"
     gem "omniauth-github", "~> 2.0"
     gem "omniauth-rails_csrf_protection", "~> 1.0"
     ```
   - Run `bundle install`. The `omniauth-rails_csrf_protection` gem
     hooks into Rails' CSRF protection; the `omniauth-github` gem
     provides the strategy; `omniauth` is the base. No conflicts
     with `octokit` (the strategy uses `octokit` under the hood but
     only on token exchange, not on subsequent API calls — we use
     our own `GithubClient`).
   - **Decision: `omniauth-rails_csrf_protection` (close plan risk).**
     Cost: one extra gem. Benefit: standard CSRF posture for the
     OmniAuth request phase. The gem auto-defines the standard
     OmniAuth routes (`POST /auth/github` etc.) inside a
     `with_omniauth_provider_constraint` block; the failure route
     is NOT auto-defined and must be added manually.
   - `config/initializers/omniauth.rb`:
     ```ruby
     Rails.application.config.middleware.use OmniAuth::Builder do
       provider :github,
                ENV.fetch("GITHUB_CLIENT_ID") { Rails.application.credentials.dig(:github, :client_id) },
                ENV.fetch("GITHUB_CLIENT_SECRET") { Rails.application.credentials.dig(:github, :client_secret) },
                scope: "repo"
     end

     OmniAuth.config.allowed_request_methods = %i[post]
     OmniAuth.config.silence_get_warning = true

     if Rails.env.test?
       OmniAuth.config.test_mode = true
       # Tests fill OmniAuth.config.mock_auth[:github] per-case.
     end
     ```
   - The `ENV.fetch(...) { credentials fallback }` pattern means:
     dev / test / production-with-env wins; production-with-credentials
     falls back. Either path is valid.

2. **Plan step 4 (sign-in form) + plan step 5 — routes + sign-in
   button.**
   - `config/routes.rb` adds (above the harness mount):
     ```ruby
     # omniauth-rails_csrf_protection auto-routes:
     #   POST /auth/:provider   → Auth::CallbacksController#passthrough
     #   GET  /auth/:provider/callback → Auth::CallbacksController#:provider
     #   POST /auth/:provider/callback → Auth::CallbacksController#:provider
     # The gem's middleware is mounted via `use OmniAuth::Builder`
     # in the initializer above; the routes are auto-generated.
     get "/auth/failure", to: "auth/failures#failure", as: :auth_failure
     ```
   - **Verify with** `bin/rails routes | grep auth` — should show
     at least:
     - `POST /auth/github` (auto, by the gem)
     - `GET|POST /auth/github/callback` (auto, by the gem)
     - `GET /auth/failure` (manual, above)
   - `app/views/layouts/application.html.erb` adds a sign-in form
     in the nav:
     ```erb
     <nav>
       <%= link_to "PRs", pull_requests_path %>
       <%= link_to "Reviews", reviews_path %>
       <%= link_to "Repositories", repositories_path %>
       <%= link_to "Harness runs", "/harness/runs" %>
       <% if signed_in? %>
         <span class="current-user">@<%= current_user.github_login %></span>
       <% else %>
         <%= button_to "Sign in with GitHub", "/auth/github", method: :post, class: "sign-in" %>
       <% end %>
     </nav>
     ```
   - The `button_to` (form-POST) is critical — a `link_to` would be
     a GET and would be rejected by both `OmniAuth.config.allowed_request_methods`
     and `omniauth-rails_csrf_protection`.

3. **Plan step 6 — `Auth::CallbacksController#github`.**
   - `app/controllers/auth/callbacks_controller.rb`:
     ```ruby
     class Auth::CallbacksController < ApplicationController
       def github
         auth = request.env["omniauth.auth"]
         return redirect_to(repositories_path, alert: "GitHub did not return credentials.") if auth.blank?

         user = User.find_or_initialize_by(github_id: auth["uid"])
         user.github_login = auth.dig("info", "nickname") || auth.dig("info", "name")
         user.name         = auth.dig("info", "name")
         user.email        = auth.dig("info", "email")
         user.avatar_url   = auth.dig("info", "image")
         user.github_access_token = auth.dig("credentials", "token")
         user.github_scope        = Array(auth.dig("credentials", "scope") || auth.dig("extra", "scope")).join(",")
         user.connected_at = Time.current
         user.save!

         session[:user_id] = user.id
         flash[:notice] = "Connected as @#{user.github_login}."
         redirect_to safe_omniauth_origin || repositories_path
       end

       private

       def safe_omniauth_origin
         origin = request.env["omniauth.origin"]
         return nil if origin.blank?
         # Only allow same-origin to prevent open-redirect.
         return nil unless origin.start_with?("/")
         origin
       end
     end
     ```
   - The `safe_omniauth_origin` helper prevents an open-redirect
     vulnerability: an attacker can set `omniauth.origin` to
     `https://evil.example.com/` and harvest referrals. Only
     same-origin paths (starting with `/`) are honored.
   - The `find_or_initialize_by(github_id: ...)` upsert is keyed
     on the GitHub user ID, not the login — the login can change
     (user renames their GitHub account) but the ID is permanent.

4. **Plan step 7 — `Auth::FailuresController#failure`.**
   - `app/controllers/auth/failures_controller.rb`:
     ```ruby
     class Auth::FailuresController < ApplicationController
       def failure
         message = params[:message] || "unknown"
         strategy = request.env.dig("omniauth.error.strategy", :name) || "github"
         flash[:alert] = "Could not sign in with #{strategy.titleize}: #{message.tr('_', ' ')}."
         redirect_to repositories_path
       end
     end
     ```

5. **Plan step 16 (partial) — filter parameters.**
   - `config/initializers/filter_parameter_logging.rb`:
     ```ruby
     Rails.application.config.filter_parameters += [
       :passw, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn,
       :github_access_token,
       :encrypted_github_access_token
     ]
     ```
   - This prevents Rails from logging the raw token in dev/test
     when the `User#github_access_token` is set via `update!`. The
     encrypted-column form is also filtered as belt-and-suspenders.

6. **Tests.**
   - `test/controllers/auth/callbacks_controller_test.rb` covers the
     four cases in the acceptance criteria. Uses
     `OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(...)`
     in `setup` and `OmniAuth.config.mock_auth[:github] = nil` in
     `teardown`.
   - `test/integration/github_oauth_flow_test.rb` drives the full
     request cycle through the router. The test confirms that the
     `Sign in with GitHub` button is rendered for an unauthenticated
     user, the form POST hits the OmniAuth route, the callback
     upserts the user, and `current_user` is populated after the
     redirect. Uses the same `OmniAuth.config.test_mode = true` /
     `mock_auth` setup as the controller test.

## Risks

- **`omniauth-rails_csrf_protection` vs. test mode.** In test mode,
  `OmniAuth.config.test_mode = true` short-circuits the real
  request phase and the test sets `mock_auth[:github]` directly.
  The CSRF protection gem still requires POST, so the test must
  POST to `/auth/github` (not GET). The integration test's
  `post "/auth/github"` is correct.
- **`OmniAuth.config.test_mode` leaks across tests.** If one test
  sets `mock_auth[:github]` and another test runs without
  resetting it, the second test may unexpectedly authenticate.
  Use `setup` + `teardown` symmetrically: `mock_auth[:github] =
  nil` in `teardown` of every test that sets it. The
  `application.rb` initializer sets `test_mode = true` globally;
  individual tests opt in to a specific auth hash.
- **Auto-routed OmniAuth paths.** The `omniauth-rails_csrf_protection`
  gem auto-routes `POST /auth/:provider` and
  `GET|POST /auth/:provider/callback` via the standard
  `OmniAuth::Routes` helper. We do NOT add explicit `match` routes
  — that would double-mount. Verify with `bin/rails routes | grep
  auth` to confirm only the gem's routes are present plus our
  manual `/auth/failure`.
- **Open-redirect on `omniauth.origin`.** The callback honors
  `omniauth.origin` if set, but only if it starts with `/`. A
  malicious auth response that sets `omniauth.origin =
  "https://evil.example.com/steal"` is rejected. This is critical
  because OAuth providers do NOT validate the `state` param
  against the application — an attacker who triggers a victim's
  OAuth flow can set `state=...&origin=https://evil/` and the
  victim lands on the attacker's site. The same-origin check is
  the only protection.
- **`auth["info"]["email"]` may be nil** if the user has set their
  GitHub email to private. The model has `email:string` (no
  `null: false`), so this is fine. The callback simply stores nil.
- **Token can be `nil`** if the user revokes the app between the
  request and the callback. The model stores nil, and the connect
  flow in Phase 3 will fail with a clear flash. No special
  handling here.
- **Concurrent first-time sign-in.** Two concurrent callbacks for
  the same `github_id` would race on `find_or_initialize_by` +
  `save!`. The `users.github_id` unique index would catch the
  second one with `ActiveRecord::RecordNotUnique`. Wrap the upsert
  in a `with_lock` or `rescue` block to handle this — but in
  practice, the same user signing in twice in the same second
  is exceedingly rare; accept the rare 500 for now and add a
  rescue if it surfaces in production.
- **`Rails.application.credentials` may not be configured.** In
  dev, `Rails.application.credentials` returns an empty
  `ActiveSupport::EncryptedConfiguration` instance — `dig` on
  empty returns nil, `ENV.fetch` returns nil, the `Github`
  strategy raises on nil credentials. The initializer is safe
  to load (no network call), but the OAuth flow will fail at
  request time if neither env var nor credential is set. Log a
  warning in the initializer if both are nil.
- **Filter parameters list duplicates `:token`.** The default
  Rails list already includes `:token` (in `:passw, :secret,
  :token, ...`). The `github_access_token` attribute is suffixed
  with `token` so it would already be filtered; we add the
  explicit names anyway as a documentation aid and to catch the
  encrypted-column form which doesn't end in `token`.

## Verification

```bash
# 1. Gems resolve
bundle show omniauth-github
bundle show omniauth-rails_csrf_protection

# 2. Initializer boots without raising
bin/rails runner "puts OmniAuth::Strategies::GitHub.inspect"

# 3. Routes registered
bin/rails routes | grep -E "auth"
# expect: POST /auth/github, GET|POST /auth/github/callback, GET /auth/failure

# 4. Controller tests pass
bin/rails test test/controllers/auth/

# 5. Integration test passes
bin/rails test test/integration/github_oauth_flow_test.rb

# 6. Full suite still green
bin/rails test test/ engines/harness/test/

# 7. Manual smoke (in dev)
bin/rails server
# visit http://localhost:3000/repositories — should render with
# "Sign in with GitHub" button (no current_user)
# click → real OAuth dance (if GITHUB_CLIENT_ID set)
# land on /repositories with "Connected as @login" notice
```

Expected: 79 → ~85-89 runs (callbacks controller + integration +
parameter filter test).

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
