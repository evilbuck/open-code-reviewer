---
status: completed
phase: 3
order: 3
plan: plan-github-oauth-connect.md
phases_overview: plan-github-oauth-connect-phases.md
difficulty: medium
model_hint: capable general model — new controller + view + Octokit integration + checkbox form + idempotent create
buck_hint: /b-build
ralph_complexity: single
goal: "A signed-in human can visit `/repositories/connect`, see the GitHub repos they have access to (via `Octokit::Client.new(access_token: current_user.github_access_token).repositories`), multi-select via checkboxes (already-connected repos pre-checked), and POST the form to create / preserve `Repository` rows scoped to their `User`; the `/repositories` index shows a 'Connect to GitHub' / 'Connect more repos' link instead of the old 'Add repository' form link."
files:
  - app/controllers/repositories/connects_controller.rb
  - app/views/repositories/connect.html.erb
  - app/controllers/repositories_controller.rb
  - app/services/github_client.rb
  - app/views/repositories/index.html.erb
  - app/views/layouts/application.html.erb
  - test/controllers/repositories/connects_controller_test.rb
  - test/services/github_client_test.rb
  - test/controllers/repositories_controller_test.rb
from_plan_steps: [8 (Repositories::ConnectsController part), 9, 10, 11 (Connect button in nav), 17 (README — actually this is Phase 5)]
depends_on: [1, 2]
dependency_type: HARD
acceptance_criteria:
  - "[ ] `app/services/github_client.rb` adds two class methods: `GithubClient.for_user(user)` returns a `GithubClient` constructed with `user.github_access_token`; `GithubClient.for_repository(repo)` returns a `GithubClient` constructed with `repo.user&.github_access_token || ENV[\"GITHUB_TOKEN\"]` (preserves the env-token fallback for orphan repositories). The existing `GithubClient.new(token:)` constructor is unchanged."
  - "[ ] `app/controllers/repositories/connects_controller.rb` defines a `Repositories::ConnectsController` that inherits from `ApplicationController` and includes a `before_action :require_github_identity!` (the concern method from Phase 1). Two actions: `index` (GET) calls `Octokit::Client.new(access_token: current_user.github_access_token).repositories` (wrap in `rescue Octokit::Error => e` and flash the error), merges the result against `current_user.repositories` keyed on `[owner, name]` to set a `connected` boolean, and renders the checkbox form; `create` (POST) iterates `params[:repos].select { |_i, v| v[\"selected\"] == \"1\" }` (or the equivalent checkbox array convention), and for each selected repo calls `Repository.find_or_create_by(user_id: current_user.id, owner: ..., name: ..., default_branch: ...)` (idempotent), then redirects to `repositories_path` with a flash listing the count of newly connected repos."
  - "[ ] The `Repositories::ConnectsController` also defines a private helper `safe_github_repos(client)` that wraps `client.repositories` and rescues `Octokit::Unauthorized` (flash 'token revoked or expired') and `Octokit::Error` (flash 'GitHub API error: ...'); returns an empty array on error so the page renders with an empty list and the flash"
  - "[ ] `app/views/repositories/connect.html.erb` renders: a heading 'Connect GitHub repositories' with a subtitle showing `@<%= current_user.github_login %>`; a `<%= form_with url: repositories_connect_path, method: :post %>` containing a checkbox per repo (the checkbox's `name` is the `repos[i][selected]` convention), a hidden field per repo for `owner` and `name` and `default_branch`; pre-checked boxes for already-connected repos; a 'Connect selected' submit button; a 'Cancel' link to `repositories_path`; a note that the list is capped at 30 (the default `Octokit::Client#repositories` page)"
  - "[ ] `app/views/repositories/index.html.erb` replaces the 'Add repository' form link with: when `signed_in?` — a 'Connect more repos' button_to linking to `repositories_connect_path` (GET, so a `link_to` is fine); when `!signed_in?` — a 'Connect to GitHub' link to `/auth/github` (the existing layout sign-in form handles the actual POST)"
  - "[ ] `app/views/layouts/application.html.erb` adds a 'Connected as @<login>' indicator next to the existing 'Sign in' / 'Sign out' section: when `signed_in?`, show `@<%= current_user.github_login %>`"
  - "[ ] `test/controllers/repositories/connects_controller_test.rb` covers: GET without auth redirects to `repositories_path` with flash; GET with auth renders 200 and shows the repos from the stubbed Octokit; GET pre-checks already-connected repos; POST with a single selected repo creates 1 `Repository` row scoped to `current_user`; POST with a re-selected already-connected repo is idempotent (no duplicate row); POST with no repos selected creates 0 new rows; POST under Octokit::Error renders the index with a flash and a 200; (mock Octokit via `allow(Octokit::Client).to receive(:new).and_return(fake_client)` in `setup`)"
  - "[ ] `test/services/github_client_test.rb` covers: `GithubClient.for_user(user)` constructs with the user's token; `GithubClient.for_repository(repo)` for a user-owned repo uses the user's token; `GithubClient.for_repository(orphan_repo)` (user is nil) uses `ENV[\"GITHUB_TOKEN\"]`"
  - "[ ] `test/controllers/repositories_controller_test.rb` is updated: the existing 'new renders form' and 'create with valid params' and 'create with duplicate' tests are REMOVED (the manual create flow is gone); a new test 'index shows Connect more repos when signed in' asserts the link/button; 'index shows Connect to GitHub when not signed in' asserts the unauthenticated state"
  - "[ ] `bin/rails test test/ engines/harness/test/` exits 0; baseline 79 + Phase 2 ~10 = ~89 runs preserved; new tests in this phase pass"
  - "[ ] `bin/rails runner \"puts Repositories::ConnectsController.inspect\"` works (controller loads without raising)"
  - "[ ] No OmniAuth strategy change, no User model change, no migration, no job change in this phase"
completed_at: 2026-06-13
completed_by: b-build
memory:
  - memory/github-oauth-all-phases-complete-2026-06-13.md
---

# Phase 3: Connect flow (repos list + selection)

## User Goal

A human (developer, code reviewer) can click **Connect to GitHub**,
complete GitHub's OAuth consent, see a list of repos they have access
to, multi-select the ones they want opencode-reviewer to watch, and
hit **Connect selected**. Phases are slices of that single outcome.

## Context

Phases 1-2 produced a `User` model, an OmniAuth callback that
upserts the user, and the `current_user` session helper. Phase 3
is the user-facing repo-selection flow: a signed-in human visits
`/repositories/connect`, sees the GitHub repos they have access to
(queried via `Octokit::Client.new(access_token: current_user.github_access_token).repositories`),
multi-selects via checkboxes, and POSTs the form to idempotently
create `Repository` rows scoped to their `User`.

This is the first phase that exercises the new `current_user` flow
end-to-end (the user is signed in, sees a list, makes a choice).

**User goal (inherited):** GitHub-OAuth-driven repo connection
per human user.

## Implementation Details

Three of the plan's 16 scope items land in this phase (8 partial —
the `Repositories::ConnectsController` part only, not the scope
changes to existing flows which is Phase 4; 9; 10; 11 partial — the
"Connect to GitHub" / "Connect more repos" link is part of this
phase, the "Connected as @login" indicator is also here).

1. **Plan step 9 (preparation) — `GithubClient.for_user` and
   `GithubClient.for_repository`.**
   - `app/services/github_client.rb` adds two class methods:
     ```ruby
     class GithubClient
       def self.for_user(user)
         new(token: user&.github_access_token)
       end

       def self.for_repository(repository)
         token = repository.user&.github_access_token || ENV["GITHUB_TOKEN"]
         new(token: token)
       end

       # ... existing initialize(token: nil) + list_open_pull_requests etc. ...
     end
     ```
   - The existing `GithubClient.new(token: nil)` constructor is
     unchanged; the new class methods are sugar on top. The
     `for_repository` helper is used by Phase 4 (`TriggerReviewJob`,
     `PullRequestsController`). The `for_user` helper is used in
     this phase's connect controller (via `Octokit::Client.new`,
     not `GithubClient`, but the spec is the same).

2. **Plan step 8 (partial) — `Repositories::ConnectsController`.**
   - `app/controllers/repositories/connects_controller.rb`:
     ```ruby
     class Repositories::ConnectsController < ApplicationController
       before_action :require_github_identity!

       def index
         client = Octokit::Client.new(access_token: current_user.github_access_token)
         github_repos = safe_github_repos(client)
         connected_keys = current_user.repositories.pluck(:owner, :name).map { |o, n| [ o, n ] }.to_set
         @repos = github_repos.map do |gr|
           {
             owner: gr.owner.login,
             name: gr.name,
             default_branch: gr.default_branch,
             connected: connected_keys.include?([ gr.owner.login, gr.name ])
           }
         end
       end

       def create
         selected = Array(params[:repos]).select { |_i, v| v[:selected] == "1" }
         newly_created = 0
         selected.each do |_i, v|
           attrs = { user_id: current_user.id, owner: v[:owner], name: v[:name], default_branch: v[:default_branch].presence || "main" }
           repo = Repository.find_or_create_by(attrs)
           newly_created += 1 unless repo.previously_new_record?
         end
         # Note: `find_or_create_by` doesn't track `previously_new_record?` in
         # Rails 6+; use a different idiom:
         #   existed = Repository.exists?(user_id: current_user.id, owner: v[:owner], name: v[:name])
         #   Repository.create!(...) unless existed
         flash[:notice] = "Connected #{newly_created} new #{'repository'.pluralize(newly_created)}."
         redirect_to repositories_path
       end

       private

       def safe_github_repos(client)
         client.repositories
       rescue Octokit::Unauthorized
         flash.now[:alert] = "Your GitHub token was revoked or expired. Please sign in again."
         []
       rescue Octokit::Error => e
         flash.now[:alert] = "GitHub API error: #{e.message}"
         []
       end
     end
     ```
   - **Important correction on the `previously_new_record?` pattern.**
     The idiomatic Rails way to count newly created rows with
     `find_or_create_by` is:
     ```ruby
     existed = Repository.where(user_id: current_user.id, owner: v[:owner], name: v[:name]).exists?
     repo = Repository.find_or_create_by(...)
     newly_created += 1 unless existed
     ```
     The comment in the snippet above flags this for the
     implementer. Use the explicit-existence-check pattern.
   - The `before_action :require_github_identity!` uses the helper
     from Phase 1's `CurrentUser` concern. An anonymous visitor
     hits `/repositories/connect` and is redirected to
     `repositories_path` with the flash "Please connect to GitHub
     first." This is the right behavior — the connect page makes
     no sense without an identity.
   - The view uses `params[:repos]` as a hash (each checkbox has a
     stable index `i`, hidden fields have `repos[i][owner]`,
     `repos[i][name]`, etc.). The Rails convention is to permit
     a nested hash with `params.require(:repos).permit!` (or a
     narrow `permit(:selected, :owner, :name, :default_branch)`
     with an array-of-hashes shape). The implementation choice
     depends on how the form is rendered; the acceptance criterion
     is "POST with the conventional shape works."

3. **Plan step 10 — checkbox view.**
   - `app/views/repositories/connect.html.erb`:
     ```erb
     <h1>Connect GitHub repositories</h1>
     <p>Signed in as @<%= current_user.github_login %>. Pick the repositories opencode-reviewer should watch.</p>

     <% if @repos.empty? %>
       <p>No repositories found on GitHub, or an error occurred. <%= link_to "Back", repositories_path %></p>
     <% else %>
       <%= form_with url: repositories_connect_path, method: :post, local: true do |f| %>
         <ul class="repos">
           <% @repos.each_with_index do |repo, i| %>
             <li>
               <%= check_box_tag "repos[#{i}][selected]", "1", repo[:connected], id: "repos_#{i}_selected" %>
               <%= label_tag "repos_#{i}_selected", "#{repo[:owner]}/#{repo[:name]}" %>
               <%= hidden_field_tag "repos[#{i}][owner]", repo[:owner] %>
               <%= hidden_field_tag "repos[#{i}][name]", repo[:name] %>
               <%= hidden_field_tag "repos[#{i}][default_branch]", repo[:default_branch] %>
               <% if repo[:connected] %><span class="badge">already connected</span><% end %>
             </li>
           <% end %>
         </ul>
         <p>
           <%= submit_tag "Connect selected", class: "primary" %>
           <%= link_to "Cancel", repositories_path %>
         </p>
         <p class="hint">Showing the first 30 repositories. <%= link_to "Refresh", repositories_connect_path %>.</p>
       <% end %>
     <% end %>
     ```
   - The "Showing the first 30" hint is a known limit. The
     `Octokit::Client#repositories` call defaults to the first
     page of 30 results. For users with hundreds of repos, this
     is a follow-up (the plan calls it out as a risk).

4. **Plan step 11 (partial) — Repositories index + layout nav.**
   - `app/views/repositories/index.html.erb`: replace the existing
     "Add repository" link with conditional content:
     ```erb
     <h1>Repositories</h1>

     <% if signed_in? %>
       <p><%= link_to "Connect more repos", repositories_connect_path %></p>
     <% else %>
       <p>Sign in with GitHub to connect repositories, or add one manually below.</p>
     <% end %>

     <ul>
       <% @repositories.each do |repo| %>
         <li>
           <%= repo.full_name %>
           <% if signed_in? && repo.user_id == current_user.id %>
             <%= button_to "Remove", repository_path(repo), method: :delete, data: { turbo_confirm: "Remove #{repo.full_name}?" } %>
           <% end %>
         </li>
       <% end %>
     </ul>
     ```
   - **Note: the destroy button is gated on `repo.user_id ==
     current_user.id`.** Phase 4 will move the ownership check to
     the controller; in this phase the conditional render is
     enough to prevent users from seeing buttons for repos they
     don't own. The Phase 4 controller check is the source of
     truth.
   - `app/views/layouts/application.html.erb`: add the
     "Connected as @login" indicator (already partly added in
     Phase 2; refine here):
     ```erb
     <% if signed_in? %>
       <span class="current-user">@<%= current_user.github_login %></span>
     <% else %>
       <%= button_to "Sign in with GitHub", "/auth/github", method: :post, class: "sign-in" %>
     <% end %>
     ```
   - The "Sign out" button is NOT added in this phase — that's a
     Phase 5 deliverable (the route is added there).

5. **Tests.**
   - `test/controllers/repositories/connects_controller_test.rb`
     covers the six cases in the acceptance criteria. The
     Octokit stub is set up via
     `allow(Octokit::Client).to receive(:new).and_return(fake_client)`
     where `fake_client` is an OpenStruct that responds to
     `repositories` with an array of OpenStructs.
   - `test/services/github_client_test.rb` extends the existing
     file (if any) with the three `for_user` / `for_repository`
     cases. Verify that the existing tests still pass after the
     class methods are added (no constructor change).
   - `test/controllers/repositories_controller_test.rb` removes
     the obsolete "new renders form" / "create with valid params"
     / "create with duplicate" tests and adds the two new
     visibility tests. The "destroy" test is preserved and will
     be re-asserted in Phase 4 (with the ownership check).

## Risks

- **`Octokit::Client#repositories` returns `Sawyer::Resource` not
  `OpenStruct`.** The stub should use `OpenStruct.new(...)` for
  test purposes (matches the existing `test/services/github_client_test.rb`
  pattern), but the real client returns `Sawyer::Resource` objects
  with attribute access (`gr.owner.login`). The controller uses
  `gr.owner.login` and `gr.default_branch` — the stub must return
  objects that respond to both. `OpenStruct` works.
- **The first 30 repos cap.** `Octokit::Client#repositories` returns
  the most recently updated repos, capped at 30 per page. Users
  with hundreds of repos will only see the first 30. The view
  notes this. Pagination is a follow-up.
- **Idempotency under race.** Two concurrent POSTs to the connect
  endpoint with the same `(user_id, owner, name)` could race
  on the partial unique index. The second insert raises
  `ActiveRecord::RecordNotUnique`. The controller's
  `find_or_create_by` doesn't catch this — wrap in a `rescue`
  block that swallows the duplicate. The `newly_created` count
  may be off by one in this race, but the user's experience is
  correct (the repo is connected, no duplicate row).
- **`repositories_connect_path` URL helper.** With the controller
  namespaced under `Repositories::`, the standard Rails routing
  gives us `repositories_connect_path` and
  `repositories_connect_index_path` depending on whether we use
  `resource :connect` or `resources :connects`. The cleanest
  approach: `scope path: "repositories", module: "repositories" do
  resource :connect, controller: "connects", only: %i[index create]
  end` — gives `repositories_connect_path` for the collection
  and avoids the awkward `connects_path` (which would be a sibling
  of `repositories_path`).
- **`before_action :require_github_identity!` redirect target.**
  The helper from Phase 1 redirects to `repositories_path` with
  a flash. For the connect page specifically, redirecting to the
  repositories index is fine — the user can click "Sign in with
  GitHub" there. There's no infinite-loop risk because
  `repositories_path` itself doesn't include the connect endpoint.
- **Checkbox form encoding.** The form uses `check_box_tag` with
  a `name` like `repos[0][selected]`. Rails parses this into
  `params[:repos] = { "0" => { "selected" => "1", ... }, "1" =>
  ... }`. The controller iterates this hash. An unchecked
  checkbox sends no `selected` key for that index — the helper
  filter `v[:selected] == "1"` correctly excludes unchecked
  rows.
- **Empty `params[:repos]` on POST.** If the user unchecks
  everything and submits, `params[:repos]` is `{}`. The filter
  produces an empty array; `newly_created = 0`; the flash says
  "Connected 0 new repositories." That's correct behavior.
- **`User#github_access_token` could be nil** if the user revoked
  the OAuth app between callback and the connect flow. The
  `Octokit::Client.new(access_token: nil)` would fail. The
  `safe_github_repos` rescue catches the resulting
  `Octokit::Unauthorized` and flashes "token revoked or expired."
  The user must sign in again.

## Verification

```bash
# 1. Controller loads
bin/rails runner "puts Repositories::ConnectsController.inspect"

# 2. Routes registered
bin/rails routes | grep -E "repositories"
# expect: /repositories/connect (GET + POST)

# 3. Controller tests pass
bin/rails test test/controllers/repositories/connects_controller_test.rb
bin/rails test test/services/github_client_test.rb
bin/rails test test/controllers/repositories_controller_test.rb

# 4. Full suite still green
bin/rails test test/ engines/harness/test/

# 5. Manual smoke (in dev, with GITHUB_CLIENT_ID set)
bin/rails server
# visit http://localhost:3000/repositories/connect
#   → see list of repos (or empty + flash if Octokit fails)
# check 2 repos, click Connect selected
#   → redirected to /repositories with "Connected 2 new repositories" notice
# visit /repositories/connect again
#   → 2 repos pre-checked, plus the rest unchecked
```

Expected: 79 → ~93-95 runs (controller + service + repository index
update tests).

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
