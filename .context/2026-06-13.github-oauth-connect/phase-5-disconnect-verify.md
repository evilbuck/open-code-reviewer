---
status: completed
phase: 5
order: 5
plan: plan-github-oauth-connect.md
phases_overview: plan-github-oauth-connect-phases.md
difficulty: easy
model_hint: small/fast general model — disconnect endpoint, integration test sweep, README; bounded and mechanical
buck_hint: /b-build
ralph_complexity: single
goal: "A signed-in human can click 'Sign out' to disconnect their GitHub identity (clears the encrypted access token and the session, but preserves all `Repository` and `Review` rows); an end-to-end integration test proves the full flow (sign in → connect repos → trigger review → see review); the README documents the new env vars and the flow; `bin/rails test` is green at ~100 runs."
files:
  - config/routes.rb
  - app/controllers/sessions_controller.rb
  - app/views/layouts/application.html.erb
  - test/integration/github_oauth_flow_test.rb (extended — full flow)
  - test/controllers/sessions_controller_test.rb
  - test/integration/review_flow_test.rb
  - README.md
  - .context/memory/github-oauth-phasing-2026-06-13.md
  - .context/memory/index.md
from_plan_steps: [14 (disconnect — full), 15 (integration test full), 16 (README)]
depends_on: [1, 2, 3, 4]
dependency_type: HARD
acceptance_criteria:
  - "[ ] `config/routes.rb` adds `delete \"/auth/github\", to: \"sessions#destroy\", as: :sign_out` (or similar — the path is conventional Rails)"
  - "[ ] `app/controllers/sessions_controller.rb` `#destroy` is upgraded: `current_user&.update!(github_access_token: nil, github_scope: nil)` (clears the encrypted token and scopes), then `reset_session`, then `flash[:notice] = \"Disconnected from GitHub.\"`, then `redirect_to repositories_path`. (Note: the `User` row is preserved so review history survives. The `connected_at` is NOT reset — the user is still discoverable by `github_id` if they reconnect.)"
  - "[ ] `app/views/layouts/application.html.erb` adds a 'Sign out' button when `signed_in?`: `<%= button_to \"Sign out\", sign_out_path, method: :delete, class: \"sign-out\" %>` next to the 'Connected as @login' indicator"
  - "[ ] `test/controllers/sessions_controller_test.rb` is filled in (the Phase 1 placeholder is replaced): `setup` signs in as `users(:one)` (with the test-only `sign_in_as` helper from Phase 4); `delete sign_out_path` clears the session AND asserts that `users(:one).reload.github_access_token` is nil; `delete sign_out_path` does NOT delete the `User` row (asserts `User.exists?(users(:one).id)`)"
  - "[ ] `test/integration/github_oauth_flow_test.rb` is extended to drive the full flow: sign in via OmniAuth mock → land on `/repositories` with `current_user` set → visit `/repositories/connect` → see the mocked Octokit repos → select 2 → POST → land on `/repositories` with 2 new `Repository` rows scoped to `current_user` → visit `/pull_requests` → see the 2 repos → POST a review for one PR → assert `TriggerReviewJob` is enqueued (via `assert_enqueued_with`) and that the user-scoped token was used (stub `GithubClient.for_repository` and assert the call); finally, `delete sign_out_path` → assert `current_user.reload.github_access_token` is nil and the session is cleared; assert that the 2 `Repository` rows and any `Review` rows still exist"
  - "[ ] `test/integration/review_flow_test.rb` is extended to verify that the env-token fallback works for orphan repositories (a `Repository.create!(owner:, name:)` with no user): the index shows the orphan, the review trigger uses `ENV[\"GITHUB_TOKEN\"]` (stub `GithubClient.for_repository` and assert the env token is passed)"
  - "[ ] `README.md` adds a section 'GitHub OAuth' with: (a) a description of the flow (Connect to GitHub → consent → repo list → select → connect); (b) the env vars `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`, `GITHUB_OAUTH_CALLBACK_URL` (default `http://localhost:3000/auth/github/callback` in dev, set explicitly in prod); (c) the credential keys `github.client_id` and `github.client_secret` as the fallback when env vars are not set; (d) a note that the existing `GITHUB_TOKEN` env var is preserved as a fallback for repositories without an owner (legacy rows); (e) a short paragraph on scopes (`repo` is requested, which covers private repos + PR comments + webhook admin) and why webhook installation is not in scope"
  - "[ ] `bin/rails test test/ engines/harness/test/` exits 0; target ≥ 95 runs (the new integration test in this phase adds several assertions but no new files; the existing integration test's flow coverage expands)"
  - "[ ] Manual smoke (in dev): `bin/rails server` → sign in with a real GitHub account → connect 2 repos → trigger a review on a real PR → see the review in the reviews list → sign out → confirm the session is cleared and `User#github_access_token` is nil → visit `/repositories` again and see only the orphan rows (your repos are gone, but they ARE NOT deleted from the DB)"
  - "[ ] Memory write-up: `.context/memory/github-oauth-phasing-2026-06-13.md` records the phasing decisions, the partial-unique index approach, the test-only `sign_in_as` pattern, and any open follow-ups (pagination on the connect page, webhook installation, etc.)"
  - "[ ] `.context/memory/index.md` adds an entry for the new memory file with topic `github-oauth` and status `completed` (or `active` if follow-ups remain)"
  - "[ ] No model change, no migration, no OmniAuth change, no new controller (other than the existing sessions#destroy upgrade), no new view (other than the layout's Sign out button) is touched in this phase"
completed_at: 2026-06-13
completed_by: b-build
memory:
  - memory/github-oauth-all-phases-complete-2026-06-13.md
---

# Phase 5: Disconnect + integration verification

## User Goal

A human (developer, code reviewer) can click **Connect to GitHub**,
complete GitHub's OAuth consent, see a list of repos they have access
to, multi-select the ones they want opencode-reviewer to watch, and
hit **Connect selected**. Phases are slices of that single outcome.

## Context

Phases 1-4 produced a fully working data + UI + auth layer that
exercises the new multi-user model. Phase 5 closes the loop:
disconnect, the end-to-end integration test that proves the whole
flow, the README, and a memory write-up so future phases have
durable context. After this phase, a human can sign in, connect
repos, trigger reviews, sign out, and the next human to sign in
sees only their own repos.

**User goal (inherited):** GitHub-OAuth-driven repo connection
per human user.

## Implementation Details

Three of the plan's 16 scope items land in this phase (14 — full
disconnect; 15 — integration test full coverage; 16 — README).

1. **Plan step 14 (full) — `SessionsController#destroy` upgrade +
   route.**
   - `config/routes.rb` adds (above the harness mount, below the
     OmniAuth routes from Phase 2):
     ```ruby
     delete "/auth/github", to: "sessions#destroy", as: :sign_out
     ```
   - `app/controllers/sessions_controller.rb` (upgrade the Phase 1
     stub):
     ```ruby
     class SessionsController < ApplicationController
       def destroy
         current_user&.update!(github_access_token: nil, github_scope: nil)
         reset_session
         flash[:notice] = "Disconnected from GitHub."
         redirect_to repositories_path
       end
     end
     ```
   - The `update!(github_access_token: nil)` clears the encrypted
     column. The `User` row is preserved (the `github_id` /
     `github_login` / `name` / etc. are kept) so the next time the
     human signs in, `find_or_initialize_by(github_id: ...)` finds
     the existing row and re-encrypts the new token.
   - The `reset_session` prevents session-fixation attacks — a
     fresh session ID is issued.

2. **Plan step 14 (sign-out button) — layout nav.**
   - `app/views/layouts/application.html.erb`:
     ```erb
     <% if signed_in? %>
       <span class="current-user">@<%= current_user.github_login %></span>
       <%= button_to "Sign out", sign_out_path, method: :delete, class: "sign-out" %>
     <% else %>
       <%= button_to "Sign in with GitHub", "/auth/github", method: :post, class: "sign-in" %>
     <% end %>
     ```
   - The `button_to` is form-POST (with `_method=delete` in the
     hidden field, which Rails' form helper emits) — required
     because the route is `DELETE /auth/github`.

3. **Plan step 15 (full) — integration test.**
   - `test/integration/github_oauth_flow_test.rb` (extend the
     Phase 2 stub with the full flow):
     ```ruby
     class GithubOauthFlowTest < ActionDispatch::IntegrationTest
       parallelize(workers: 1)
       self.use_transactional_tests = false

       setup do
         OmniAuth.config.test_mode = true
         OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new({
           provider: "github",
           uid: "1001",
           info: { nickname: "alice", name: "Alice", email: "alice@example.com", image: "https://x/alice.png" },
           credentials: { token: "fake-token-abc", scope: "repo" }
         })
         @stub_repos = [
           OpenStruct.new(owner: OpenStruct.new(login: "acme"),  name: "widget",  default_branch: "main"),
           OpenStruct.new(owner: OpenStruct.new(login: "globex"), name: "gadget",  default_branch: "main")
         ]
         allow(Octokit::Client).to receive(:new).and_return(double(repositories: @stub_repos))
       end

       teardown do
         OmniAuth.config.mock_auth[:github] = nil
         User.delete_all
         Repository.delete_all
         Review.delete_all
       end

       test "full sign-in → connect → review → sign-out flow" do
         # 1. Visit /repositories anonymously
         get repositories_path
         assert_response :ok
         assert_select "button.sign-in"

         # 2. Sign in via OmniAuth
         post "/auth/github"
         follow_redirect!  # /auth/github/callback → /repositories
         assert_response :ok
         user = User.find_by(github_id: "1001")
         assert user
         assert_equal "fake-token-abc", user.github_access_token
         assert_select "span.current-user", /@alice/

         # 3. Visit /repositories/connect
         get repositories_connect_path
         assert_response :ok
         assert_select "input[type=checkbox]", 2
         # both repos show as unchecked (none connected yet)

         # 4. Select both, POST
         post repositories_connect_path, params: {
           repos: {
             "0" => { selected: "1", owner: "acme",  name: "widget",  default_branch: "main" },
             "1" => { selected: "1", owner: "globex", name: "gadget", default_branch: "main" }
           }
         }
         follow_redirect!
         assert_response :ok
         assert_equal 2, user.repositories.count

         # 5. Visit /pull_requests
         get pull_requests_path
         assert_response :ok

         # 6. Trigger a review (stub Octokit for PR + diff fetch)
         # ... (existing review_flow_test stubs can be reused)
         # Assert the user token is used:
         user_repo = user.repositories.first
         allow(GithubClient).to receive(:for_repository).with(user_repo).and_call_original
         # (The actual TriggerReviewJob test is in test/jobs; here we
         #  just assert the enqueue and the for_repository call.)

         # 7. Sign out
         delete sign_out_path
         follow_redirect!
         assert_response :ok
         user.reload
         assert_nil user.github_access_token
         assert User.exists?(user.id)
         # 8. Visit /repositories again — user is anonymous, sees no user-owned repos
         get repositories_path
         assert_response :ok
         assert_equal 0, user.repositories.where(user_id: user.id).count  # sanity
       end
     end
     ```
   - The test stubs Octokit at the constant level (per the
     existing pattern in `test/jobs/trigger_review_job_test.rb`).
   - The review-trigger step is intentionally minimal — the
     full review flow is covered in `test/integration/review_flow_test.rb`
     (extended in this phase to assert the env-token fallback for
     orphan repos).

4. **Plan step 16 — README.**
   - `README.md` adds a new top-level section after the existing
     "Getting Started" / "Architecture":
     ```markdown
     ## GitHub OAuth

     Each user connects their own GitHub identity to fetch and
     select repositories. The flow is:

     1. Click **Sign in with GitHub** → GitHub OAuth consent →
        land on `/repositories` with `current_user` populated.
     2. Click **Connect more repos** → `/repositories/connect`
        lists the repos the user has access to (via
        `Octokit::Client#repositories`, default 30).
     3. Multi-select via checkboxes → **Connect selected** → the
        chosen repos are added scoped to the current user.
     4. The manual review flow (`/pull_requests`) shows only the
        repos the current user has connected.

     ### Environment variables

     - `GITHUB_CLIENT_ID` — the OAuth app's client ID.
     - `GITHUB_CLIENT_SECRET` — the OAuth app's client secret.
     - `GITHUB_OAUTH_CALLBACK_URL` — defaults to
       `http://localhost:3000/auth/github/callback` in dev; set
       explicitly in production.
     - `GITHUB_TOKEN` — the legacy env-var token, used as a
       fallback for repositories without an owner (legacy rows
       from the manual-trigger build). Optional.

     Alternatively, set `github.client_id` and `github.client_secret`
     in Rails credentials (`bin/rails credentials:edit`).

     ### Scopes

     The OAuth app requests the `repo` scope. This covers:

     - Reading public + private repositories.
     - Creating / updating pull request comments.
     - Managing repository webhooks (not yet wired — webhook
       installation is a planned follow-up).

     ### Disconnect

     Click **Sign out** in the top nav. The encrypted access token
     is cleared; the session is reset; the `User` row is preserved
     (review history survives). To reconnect, click **Sign in
     with GitHub** again.
     ```
   - The README's "Architecture" section should also be updated
     to reflect the multi-user model (one paragraph noting that
     the `User` model owns the encrypted GitHub token and that
     `Repository` rows are scoped per-user via the `user_id` FK).

5. **Memory write-up.**
   - `.context/memory/github-oauth-phasing-2026-06-13.md` records:
     - The phasing rationale and the 5-phase split.
     - The decision to use partial unique indexes (vs.
       `NULLS NOT DISTINCT` or single-column uniqueness with a
       user-prefix).
     - The decision to use `omniauth-rails_csrf_protection` (vs.
       accepting weaker CSRF posture).
     - The Rails 8 AR-encryption key auto-generation (no
       credentials setup in this phase; follow-up to move keys
       into credentials once production data exists).
     - The `sign_in_as` test helper pattern (test-only route +
       controller guarded by `Rails.env.test?`).
     - Open follow-ups: pagination on `/repositories/connect`
       (default 30 cap); webhook installation via the GitHub API
       (requires per-repo `POST /repos/:owner/:name/hooks` calls);
       PR commenting (requires a new harness workflow step); org
       connections (requires a separate `Octokit#organizations`
       flow).
   - `.context/memory/index.md` adds an entry linking to the new
     memory file.

## Risks

- **The integration test is long and brittle.** It uses
  `OmniAuth.config.test_mode = true` and stubs `Octokit::Client`
  at the constant level. If the test's `setup` runs in parallel
  with another test that also touches `OmniAuth.config`, there
  could be a race. The test is marked `parallelize(workers: 1)`
  to avoid this.
- **`sign_out_path` route helper name.** The plan calls the path
  `DELETE /auth/github`. The conventional Rails helper is
  `sign_out_path` (singular) or `auth_github_path` (RESTful). The
  acceptance criterion is non-prescriptive — pick whichever the
  layout uses. The recommended name is `sign_out_path`.
- **`current_user.update!(github_access_token: nil)` writes to the
  DB.** This is a write; if the test uses `use_transactional_tests
  = true` (the default), the update rolls back at teardown. The
  test_helper's `fixtures :all` + transactional fixtures should
  handle this without explicit cleanup. The new integration test
  sets `self.use_transactional_tests = false` (matching the
  pattern in `test/integration/review_flow_test.rb`); the
  `teardown` then deletes rows explicitly.
- **The `connected_at` timestamp is NOT reset on disconnect.** The
  plan explicitly says review history must survive; the `User`
  row stays. If the user signs in again, `connected_at` is
  updated to `Time.current`. This is the right behavior.
- **The README's "Architecture" section update is out of scope
  for the test suite.** Document the multi-user model in prose,
  not via a test. The acceptance criterion is "README has a
  'GitHub OAuth' section"; the implementer can choose to update
  the "Architecture" section too, but it's not required.
- **The memory write-up's index update is manual.** The
  `.context/memory/index.md` file is hand-edited (no generator).
  Add a single row linking to the new memory file with the
  correct date / topics / status.

## Verification

```bash
# 1. Routes registered
bin/rails routes | grep -E "sign_out|auth/github"
# expect: DELETE /auth/github → sessions#destroy (as: :sign_out)

# 2. Disconnect clears the token
bin/rails runner '
  u = User.create!(github_id: 6666, github_login: "tmp", github_access_token: "secret")
  # Simulate the destroy
  u.update!(github_access_token: nil, github_scope: nil)
  u.reload
  puts "token cleared: #{u.github_access_token.inspect}"
  puts "user preserved: #{User.exists?(#{u.id})}"
  u.destroy
'

# 3. Full integration test passes
bin/rails test test/integration/github_oauth_flow_test.rb

# 4. Full suite green
bin/rails test test/ engines/harness/test/

# 5. Manual smoke (in dev)
bin/rails server
# visit http://localhost:3000/repositories
# click Sign in with GitHub → consent → land on /repositories
# click Connect more repos → see repos → select 2 → Connect selected
# visit /pull_requests → see the 2 repos
# visit /harness/runs → see the harness (independent auth)
# click Sign out → session cleared, /repositories shows the orphan
#   rows (if any) and the Sign in button
```

Expected: 79 → ~100 runs (Phase 5 adds the full-flow integration
test with ~10-15 assertions across the seven sub-steps; the
sessions controller test adds 2-3 more; the existing integration
test's flow coverage expands).

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.

After this phase completes, the GitHub OAuth + repo connection
feature is fully shipped. Run `/b-save` to write the session memory
and `/b-commit` to checkpoint. The next backlog item (if any) can
then be picked up.
