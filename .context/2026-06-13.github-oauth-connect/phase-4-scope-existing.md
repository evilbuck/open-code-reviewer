---
status: completed
phase: 4
order: 4
plan: plan-github-oauth-connect.md
phases_overview: plan-github-oauth-connect-phases.md
difficulty: medium
model_hint: capable general model — multi-file scope changes, test file updates, job token resolution; mechanical but cross-cutting
buck_hint: /b-build
ralph_complexity: multi
goal: "Existing flows (`RepositoriesController#index`, `PullRequestsController#index`, `RepositoriesController#destroy`, `TriggerReviewJob`) are scoped to `current_user.repositories` (with the env-token fallback for orphan rows); the existing controller tests are updated to drive through the new auth model."
files:
  - app/controllers/repositories_controller.rb
  - app/controllers/pull_requests_controller.rb
  - app/jobs/trigger_review_job.rb
  - app/services/github_client.rb
  - test/controllers/repositories_controller_test.rb
  - test/controllers/pull_requests_controller_test.rb
  - test/jobs/trigger_review_job_test.rb
  - test/integration/review_flow_test.rb
  - test/test_helper.rb
from_plan_steps: [8 (scope changes part), 12, 13, 14 (TriggerReviewJob + destroy ownership), 15 (test updates)]
depends_on: [1, 2, 3]
dependency_type: HARD
acceptance_criteria:
  - "[ ] `app/controllers/repositories_controller.rb` `index` is scoped: `@repositories = current_user ? current_user.repositories.ordered : Repository.ordered` (the dev/test anonymous fallback — in production the BasicAuth gate ensures a real user is present, and once Phase 1's `current_user` is wired through OAuth, this fallback only triggers for test environments where sign-in is bypassed); `destroy` is ownership-checked: returns 404 (or redirects with `flash[:alert]`) when the repo's `user_id` is non-nil and not equal to `current_user&.id`; the existing `new` / `create` actions are REMOVED (the connect flow replaces them)"
  - "[ ] `app/controllers/pull_requests_controller.rb` `index` and `create` use `current_user ? current_user.repositories.ordered.includes(:reviews) : Repository.ordered.includes(:reviews)` for the scope; the `GithubClient.new.list_open_pull_requests(repo)` call inside the index / create is replaced with `GithubClient.for_repository(repo).list_open_pull_requests(repo)` (or equivalent) so the per-repo token (user's token or env fallback) is used"
  - "[ ] `app/jobs/trigger_review_job.rb` `perform` resolves the GitHub client via `GithubClient.for_repository(repository)` instead of `GithubClient.new`; the `repository` lookup stays as `Review.find(review_id).repository` (no user-scoping in the job — the job processes a specific review, not a user's reviews)"
  - "[ ] `app/services/github_client.rb` — the `for_repository` helper is now used by `PullRequestsController` and `TriggerReviewJob`; no other changes in this phase"
  - "[ ] `test/test_helper.rb` adds an integration test helper `sign_in_as(user)` that sets `session[:user_id] = user.id` via a `post` to a debug endpoint, OR uses `IntegrationTest#open_session` + direct session manipulation, OR adds a `Rails.application.config.session_store :cookie_store, key: '_app_session'` test override. The cleanest approach: add a `def sign_in_as(user)` method on `ActionDispatch::IntegrationTest` (or include a module) that sets `session[:user_id] = user.id` via the integration session's request store. The standard pattern is `post \"/__test__/sign_in\", params: { user_id: user.id }` with a controller test-only route — but for production safety, prefer `open_session` + `session[:user_id] = user.id` directly. Use the integration test's `integration_session` accessor: `integration_session.host! \"www.example.com\"` then `post sign_in_path` (define `sign_in_path` as a test-only route that calls `session[:user_id] = params[:user_id]`). Document the chosen pattern in the test_helper comment."
  - "[ ] `test/controllers/repositories_controller_test.rb` is updated: each test calls `sign_in_as(users(:one))` in `setup`; the 'index' test creates repos for `users(:one)` AND for a second user (`users(:two)`), then asserts only `users(:one)`'s repos appear; the 'destroy' test creates a repo for `users(:two)` and asserts that `delete repository_path(other_repo)` is rejected (404 or redirect with alert)"
  - "[ ] `test/controllers/pull_requests_controller_test.rb` is updated: `setup` signs in as `users(:one)`; the two existing repos (`@repo`, `@repo2`) are reassigned to `users(:one)`; a third repo is created for `users(:two)` and is NOT shown in the index; the existing 'index renders 200 and groups PRs by repo' test passes; the 'create with valid params' test passes; the 'Octokit::Error' test passes; the 'create with invalid params' test passes"
  - "[ ] `test/jobs/trigger_review_job_test.rb` is updated: existing tests that use a `Repository.create!(...)` (no user) continue to work (the env-token fallback); a new test `user-owned repo uses user token` creates a `User` and a `Repository` with `user:`, asserts the job calls `GithubClient.for_repository(repo)` (verify via a stub of `for_repository` or via an `allow(GithubClient).to receive(:for_repository).and_return(stub_client)` that returns a stubbed client with the user's token in its initializer arg)"
  - "[ ] `test/integration/review_flow_test.rb` is updated: `setup` signs in as `users(:one)`; the existing flow tests now drive through `current_user.repositories`; no new tests added (the flow is unchanged from the user's perspective — the only difference is the token path)"
  - "[ ] `bin/rails test test/ engines/harness/test/` exits 0; baseline 79 + Phase 2 ~10 + Phase 3 ~6 = ~95 runs preserved; all new tests in this phase pass"
  - "[ ] `bin/rails runner \"puts PullRequestsController.new.send(:index) rescue puts $!.message\"` works (controller loads)"
  - "[ ] No User model change, no migration, no OmniAuth change, no view (other than the index's owner-scoped destroy button from Phase 3) is touched in this phase"
completed_at: 2026-06-13
completed_by: b-build
memory:
  - memory/github-oauth-all-phases-complete-2026-06-13.md
---

# Phase 4: Scope existing flows to current_user

## User Goal

A human (developer, code reviewer) can click **Connect to GitHub**,
complete GitHub's OAuth consent, see a list of repos they have access
to, multi-select the ones they want opencode-reviewer to watch, and
hit **Connect selected**. Phases are slices of that single outcome.

## Context

Phases 1-3 produced a `User` model, the OmniAuth callback, the
session helper, the connect controller + view, and the
`GithubClient.for_user` / `for_repository` helpers. The existing
flows (`RepositoriesController`, `PullRequestsController`,
`TriggerReviewJob`) still operate as if there's a single global
user. Phase 4 scopes them: queries filter by `current_user`, the
job uses the per-repo token, the destroy action is ownership-checked,
and the existing tests are updated to drive through the new auth
model.

**User goal (inherited):** GitHub-OAuth-driven repo connection
per human user.

## Implementation Details

Three of the plan's 16 scope items land in this phase (8 partial —
the scope changes to existing flows; 12; 13; 14 partial — the
`TriggerReviewJob` token resolution and the destroy ownership check;
15 — test updates).

1. **Plan step 8 (partial) — `RepositoriesController` scope +
   destroy ownership check.**
   - `app/controllers/repositories_controller.rb`:
     ```ruby
     class RepositoriesController < ApplicationController
       before_action :require_github_identity!, only: %i[destroy]

       def index
         @repositories = scoped_repositories.ordered
       end

       def destroy
         repository = scoped_repositories.find_by(id: params[:id])
         if repository.nil?
           flash[:alert] = "Repository not found."
           return redirect_to(repositories_path)
         end
         repository.destroy
         flash[:notice] = "Repository removed."
         redirect_to repositories_path
       end

       private

       def scoped_repositories
         if current_user
           current_user.repositories
         else
           # Dev / test fallback: anonymous visitor sees all repos
           # (which in dev are likely the orphan env-token rows).
           # In production the BasicAuth gate ensures a real user
           # is present, so this branch is unreachable there.
           Repository.all
         end
       end
     end
     ```
   - The `before_action :require_github_identity!, only: :destroy`
     prevents an anonymous user from POSTing to destroy. They
     could still GET the index (the dev/test fallback shows all
     repos), but they cannot mutate.
   - The `new` and `create` actions are removed. The connect
     flow (Phase 3) is the only way to add repositories.

2. **Plan step 12 + plan step 13 — `PullRequestsController` scope +
   per-repo token resolution.**
   - `app/controllers/pull_requests_controller.rb`:
     ```ruby
     class PullRequestsController < ApplicationController
       rescue_from Octokit::Unauthorized, with: :handle_github_unauthorized
       rescue_from Octokit::NotFound,    with: :handle_github_not_found
       rescue_from Octokit::Error,       with: :handle_github_error

       def index
         @repositories_with_prs = scoped_repositories.filter_map do |repo|
           prs = GithubClient.for_repository(repo).list_open_pull_requests(repo)
           [ repo, prs ] if prs.any?
         end
       end

       def create
         @review = Review.new(review_params.merge(status: "pending"))

         if @review.save
           TriggerReviewJob.perform_later(@review.id)
           flash[:notice] = "Review queued — you'll see it on the Reviews page in a moment."
           redirect_to reviews_path
         else
           flash.now[:alert] = @review.errors.full_messages.to_sentence
           @repositories_with_prs = scoped_repositories.filter_map do |repo|
             prs = GithubClient.for_repository(repo).list_open_pull_requests(repo)
             [ repo, prs ] if prs.any?
           end
           render :index, status: :unprocessable_entity
         end
       end

       private

       def scoped_repositories
         base = current_user ? current_user.repositories : Repository.all
         base.ordered.includes(:reviews)
       end

       # ... existing review_params + error handlers ...
     end
     ```
   - The `GithubClient.for_repository(repo)` call replaces
     `GithubClient.new.list_open_pull_requests(repo)`. The
     `for_repository` helper picks the right token (user's token
     for user-owned repos, env-token for orphans).

3. **Plan step 14 (partial) — `TriggerReviewJob` token resolution.**
   - `app/jobs/trigger_review_job.rb`:
     ```ruby
     class TriggerReviewJob < ApplicationJob
       queue_as :default

       def perform(review_id)
         review = Review.find(review_id)
         review.mark_running!
         repository = review.repository

         head_sha, diff, base_sha = fetch_pr_data(repository, review.pr_number)
         # ... existing workflow run logic ...
       end

       private

       def fetch_pr_data(repository, pr_number)
         client = GithubClient.for_repository(repository)
         pr = client.pull_request(repository.full_name, pr_number)
         diff = client.compare(repository.full_name, pr.base.sha, pr.head.sha)
         [ pr.head.sha, diff, pr.base.sha ]
       end
     end
     ```
   - The job's `repository` lookup is unchanged — the job
     processes a specific review (which has a specific
     repository). The repository's `user` association determines
     which token is used.

4. **Plan step 15 — test updates + `sign_in_as` helper.**
   - `test/test_helper.rb` adds a module that all integration
     tests include:
     ```ruby
     module SignInHelper
       def sign_in_as(user)
         # Direct session manipulation in the integration session.
         # Rails 8 doesn't ship a built-in `sign_in` helper; this
         # is the conventional pattern for tests that need to
         # bypass the OmniAuth flow.
         open_session do |s|
           s.session[:user_id] = user.id
           # ... but `open_session` returns a new session; we
           # need the current integration session to have the
           # user_id. Use the documented pattern: assign via
           # `integration_session`.
         end
         # The cleanest working approach: define a test-only
         # `SessionsController` action that sets the session,
         # or use `Rails.application.config.session_store :test`
         # to expose a session setter. The recommended pattern
         # for Rails 8 integration tests is to set the session
         # via the `cookies` accessor:
         cookies.signed[:user_id] = user.id
         # But this depends on the session_store config.
         #
         # The simplest working solution: define a test-only
         # route `post "/test/sign_in", to: "test/sessions#create"`
         # guarded by `Rails.env.test?` and use it from the
         # integration tests. The route + controller live in
         # `test/` only.
       end
     end
     ```
   - **Implementer's choice:** the helper's exact mechanism is left
     to the implementer. The acceptance criterion is "all existing
     controller tests pass with a signed-in user." The cleanest
     approach is to add a test-only route + controller in the
     `test/` directory. The route file would be `config/routes.rb`
     with a `if Rails.env.test?` guard, OR a separate
     `config/routes/test.rb` loaded conditionally.
   - Alternatively, use `OmniAuth.config.mock_auth[:github]` and
     drive the full OmniAuth flow in every test (the Phase 2
     integration test pattern). This is more realistic but slower.
   - The recommended pattern for this phase: a test-only
     `TestSessionsController#create` action that sets
     `session[:user_id] = params[:user_id]`. The route is added
     to `config/routes.rb` inside `if Rails.env.test? do ... end`.
   - `test/controllers/repositories_controller_test.rb` updates:
     - `setup { sign_in_as(users(:one)) }`
     - Index test creates a `users(:two)` and a repo for them;
       asserts that `users(:one)`'s index does NOT include
       `users(:two)`'s repo.
     - Destroy test asserts that destroying `users(:two)`'s repo
       is rejected.
   - `test/controllers/pull_requests_controller_test.rb` updates:
     - `setup { sign_in_as(users(:one)) }`
     - The two existing repos are assigned to `users(:one)`.
     - A third repo for `users(:two)` is created and asserted to
       NOT appear in the index.
   - `test/jobs/trigger_review_job_test.rb` updates:
     - Existing tests use orphan repos (no user) — they continue
       to work with the env-token fallback.
     - New test: `user-owned repo uses user token` — stubs
       `GithubClient.for_repository` and asserts the call.
   - `test/integration/review_flow_test.rb` updates:
     - `setup` signs in as `users(:one)`.
     - The existing flow tests pass through unchanged (the user
       perspective is the same; the only difference is the token
       path).

## Risks

- **`sign_in_as` helper design.** There is no Rails-blessed pattern
  for this. The two cleanest options are (a) test-only route +
  controller, (b) direct session manipulation via the integration
  session. The acceptance criterion deliberately does not lock this
  in — the implementer picks. Document the choice in the
  `test_helper.rb` comment.
- **Concurrent destroy of a repo you no longer own.** The ownership
  check uses `current_user.repositories.find_by(id: ...)` which
  scopes the lookup. A user who loses ownership between page load
  and click (e.g., another admin removed the user) gets a 404.
  This is the right behavior.
- **The dev/test anonymous fallback (`current_user ? ...
  : Repository.all`).** This is a deliberate convenience for the
  existing tests that pre-date OAuth (and the integration test
  in `test/integration/review_flow_test.rb` if it doesn't sign in).
  In production, the `BasicAuthProtected` concern runs first and
  ensures a real `current_user` is present before any controller
  action executes (because the `current_user` helper requires
  `session[:user_id]` to be set, which only happens via OmniAuth
  callback, which only happens after the BasicAuth challenge).
  This branch is therefore unreachable in production but exists
  for test ergonomics. If the implementer prefers to remove the
  fallback and force every test to sign in, that's also
  acceptable — but the test updates are then larger.
- **`GithubClient.for_repository` is called inside a loop in
  `PullRequestsController#index`.** If there are 10 repos, that's
  10 `GithubClient.new` calls. They're cheap (no network until
  the first API call), but if the implementer wants to memoize,
  the helper can be a `let` block. Don't optimize prematurely.
- **The integration test's `review_flow_test.rb` may break in
  unexpected ways.** The flow is unchanged from the user's
  perspective, but the underlying `Repository.where(...)` query
  is now scoped to `current_user`. If the test creates a repo
  without a user, the scoped query returns no rows. The test
  must sign in AND the repo must belong to the signed-in user.
- **`Review#repository` is not optional.** A `Review` always
  belongs to a `Repository`. The job's `Review.find(id).repository`
  lookup is safe — if the repository is destroyed, the review is
  destroyed too (`has_many :reviews, dependent: :destroy`).
- **CSRF on the test-only `sign_in` route.** The integration test
  uses `post` with CSRF tokens (`post ..., headers: { ... }`) or
  disables CSRF in the test env. The `ActionController::Base`
  default is to require CSRF for non-GET. If the test-only route
  is `POST`, the test must include a CSRF token or the test env
  must skip CSRF. The conventional pattern: use
  `skip_before_action :verify_authenticity_token` in the
  test-only controller.

## Verification

```bash
# 1. Controllers load
bin/rails runner "puts RepositoriesController.inspect"
bin/rails runner "puts PullRequestsController.inspect"

# 2. Token resolution works
bin/rails runner '
  u = User.create!(github_id: 7777, github_login: "tokentest", github_access_token: "user-token")
  repo = Repository.create!(user: u, owner: "acme", name: "widget")
  puts "user repo: #{GithubClient.for_repository(repo).instance_variable_get(:@token)}"
  orphan = Repository.create!(owner: "acme", name: "gadget")
  puts "orphan:    #{GithubClient.for_repository(orphan).instance_variable_get(:@token)}"
  puts "ENV:       #{ENV["GITHUB_TOKEN"].inspect}"
'

# 3. Controller tests pass (with new sign_in_as)
bin/rails test test/controllers/repositories_controller_test.rb
bin/rails test test/controllers/pull_requests_controller_test.rb

# 4. Job tests pass
bin/rails test test/jobs/trigger_review_job_test.rb

# 5. Integration test passes
bin/rails test test/integration/review_flow_test.rb

# 6. Full suite still green
bin/rails test test/ engines/harness/test/
```

Expected: 79 → ~95-100 runs (no net new test files, but several
existing tests expanded).

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
