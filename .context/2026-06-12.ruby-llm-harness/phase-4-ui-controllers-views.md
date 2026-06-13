---
status: completed
phase: 4
order: 4
plan: plan-manual-trigger-interface.md
phases_overview: plan-manual-trigger-interface-phases.md
difficulty: hard
model_hint: strongest reasoning model — multi-controller surface, auth, view templates, integration with prior phases
buck_hint: /b-build-hard
ralph_complexity: multi
goal: "A real browser session can visit /pull_requests, see PRs from all configured repos, click Review, see the review page, and manage repositories; HTTP Basic gates the app in production."
files:
  - app/controllers/concerns/basic_auth_protected.rb
  - app/controllers/application_controller.rb
  - app/controllers/pull_requests_controller.rb
  - app/controllers/reviews_controller.rb
  - app/controllers/repositories_controller.rb
  - app/views/layouts/application.html.erb
  - app/views/pull_requests/index.html.erb
  - app/views/reviews/index.html.erb
  - app/views/reviews/show.html.erb
  - app/views/repositories/index.html.erb
  - app/views/repositories/new.html.erb
  - app/views/repositories/_form.html.erb
  - config/routes.rb
  - test/controllers/pull_requests_controller_test.rb
  - test/controllers/reviews_controller_test.rb
  - test/controllers/repositories_controller_test.rb
from_plan_steps: [7, 8, 9, 10, 11]
depends_on: [3]
dependency_type: HARD
acceptance_criteria:
  - "[ ] `app/controllers/concerns/basic_auth_protected.rb` defines a concern with `included do; before_action :authenticate_via_basic!; end`; `authenticate_via_basic!` checks `Rails.env.production?`; if production, requires `ENV[\"REVIEWER_USER\"]` + `ENV[\"REVIEWER_PASSWORD\"]` (raise + render 503 if missing) and uses `http_basic_authenticate_with` style — `authenticate_or_request_with_http_token` is wrong; use `http_basic_authenticate_with(name:, password:, realm:)` if both are set; if dev/test, no-op"
  - "[ ] `ApplicationController` includes `BasicAuthProtected`"
  - "[x] `app/controllers/concerns/basic_auth_protected.rb` defines a concern with `included do; before_action :authenticate_via_basic!; end`; `authenticate_via_basic!` checks `Rails.env.production?`; if production, requires `ENV[\"REVIEWER_USER\"]` + `ENV[\"REVIEWER_PASSWORD\"]` (raise + render 503 if missing) and uses `http_basic_authenticate_with` style — `authenticate_or_request_with_http_token` is wrong; use `http_basic_authenticate_with(name:, password:, realm:)` if both are set; if dev/test, no-op"
  - "[x] `ApplicationController` includes `BasicAuthProtected`"
  - "[x] `config/routes.rb` defines `root \"pull_requests#index\"`; `resources :pull_requests, only: [:index, :create]`; `resources :reviews, only: [:index, :show]`; `resources :repositories`; `mount Harness::Engine => \"/harness\"` is preserved"
  - "[x] `PullRequestsController#index` loads `Repository.ordered.includes(:reviews)`, fetches `GithubClient#list_open_pull_requests` for each, renders grouped by repo with a Review button per PR (POST form to `/pull_requests` with hidden fields: `repository_id`, `pr_number`, `pr_title`, `pr_url`, `head_sha`, `base_sha`); catches `Octokit::Error` and renders a flash"
  - "[x] `PullRequestsController#create` builds a new `Review` from the form params (no GitHub fetch), saves with `status: \"pending\"`, enqueues `TriggerReviewJob.perform_later`, redirects to `reviews_path` with a flash"
  - "[x] `ReviewsController#index` lists `Review.recent.limit(50)` with columns: PR link, repo, status badge, started/finished, summary preview"
  - "[x] `ReviewsController#show` shows review metadata + a conditional \"View harness run\" link to `/harness/runs/<harness_run_id>` (only rendered when `harness_run_id` is present)"
  - "[x] `RepositoriesController` implements `index` (list, ordered), `new`/`create` (form takes `owner/name/default_branch`), `destroy` (Turbo confirm OR plain confirm + POST); validations surface as flash + re-render"
  - "[x] `app/views/layouts/application.html.erb` replaces the default Rails 8 layout, adds a top nav with links to `/pull_requests`, `/reviews`, `/repositories`, `/harness/runs`; minimal Hotwire; no extra JS"
  - "[x] `test/controllers/pull_requests_controller_test.rb` covers: index renders 200 and groups PRs by repo; create with valid params creates a Review row, enqueues `TriggerReviewJob`, redirects; create with invalid params re-renders index with flash; `Octokit::Error` on index renders flash and 200"
  - "[x] `test/controllers/reviews_controller_test.rb` covers: index lists reviews newest first; show renders harness link when `harness_run_id` present and omits when nil"
  - "[x] `test/controllers/repositories_controller_test.rb` covers: index lists, new renders form, create with valid params persists and redirects, create with duplicate `[owner, name]` re-renders new with errors, destroy removes the row and redirects"
  - "[x] `bin/rails test` exits 0 across host-app + engine (≥ 27 engine tests + 9 new test files in this phase + the prior 2 model + 1 service + 1 job = at least 40 tests)"
  - "[x] `curl -i http://localhost:3000/pull_requests` returns 200 in dev; `curl -i` against `RAILS_ENV=production` with no `REVIEWER_PASSWORD` returns 503"
completed_at: 2026-06-13
completed_by: buck-build

# Phase 4: UI — Controllers, Views, Routes, Auth, Layout

## User Goal

A non-engineer can hit `/pull_requests`, see open PRs across all configured
repos, click "Review" on any of them, and read the harness's structured
verdict on a dedicated review page (with a deep link to `/harness/runs/:id`
for the full step-level ledger). Phases are slices of that single outcome.

## Context

Phases 1-3 produced a fully working data + integration layer that no
human can interact with. Phase 4 is the user-facing surface: three
controllers, six views, the routes that mount them, the auth that gates
them, and the layout that ties them together. This is the largest phase
by surface area (~16 files) and the most likely to surface integration
bugs (route ordering, auth blocking the harness mount, view locals
mismatched to controller instance variables, layout partials referencing
unloaded helpers).

**User goal (inherited):** manual one-click review of real GitHub PRs.

## Implementation Details

Five of the plan's 13 steps land in this phase:

7. **Plan step 7 — BasicAuthProtected concern.**
   - `app/controllers/concerns/basic_auth_protected.rb`:
     ```ruby
     module BasicAuthProtected
       extend ActiveSupport::Concern

       included do
         before_action :authenticate_via_basic!
       end

       private

       def authenticate_via_basic!
         return unless Rails.env.production?

         user = ENV["REVIEWER_USER"].to_s
         pass = ENV["REVIEWER_PASSWORD"].to_s
         if user.empty? || pass.empty?
           render plain: "REVIEWER_USER / REVIEWER_PASSWORD env vars are required in production",
                  status: :service_unavailable
           return
         end
         authenticate_or_request_with_http_basic("opencode-reviewer") do |u, p|
           ActiveSupport::SecurityUtils.secure_compare(u, user) &
             ActiveSupport::SecurityUtils.secure_compare(p, pass)
         end
       end
     end
     ```
   - Use `ActiveSupport::SecurityUtils.secure_compare` to prevent
     timing attacks. The `&` (not `&&`) is deliberate — it returns
     `true`/`false` directly without short-circuiting.

8. **Plan step 8 — Controllers + views.** All four controllers and
   the corresponding views. See `acceptance_criteria` for the
   complete contract; key implementation notes below.
   - `PullRequestsController#index` uses
     `Repository.ordered.includes(:reviews)`. The includes avoids
     N+1 on `repo.reviews.size` in the view. Catch
     `Octokit::Unauthorized` separately from generic `Octokit::Error`
     so the flash can say "token invalid" vs "GitHub unreachable".
   - `PullRequestsController#create` does **not** re-fetch the PR.
     It builds a `Review` from the form's hidden fields. The
     stored `head_sha` is the source of truth — the job will
     re-fetch and verify in Phase 3.
   - `ReviewsController#show` does a HEAD-style check on
     `harness_run_id` (truthy? present?). The harness itself
     exposes a JSON `GET /harness/runs/:id` endpoint; the show view
     uses a plain link, not an inline render — the user clicks
     through to see the full ledger.
   - `RepositoriesController#destroy`: the form on the index page
     uses `data: { turbo_confirm: "Remove this repo?" }`; if Turbo
     is not loaded (it is, in Rails 8 default), fall back to
     `data: { confirm: "..." }` (legacy Rails UJS). For MVP, the
     default Turbo confirm is enough.

9. **Plan step 9 — Routes + root.**
   - `config/routes.rb` (only the host-app block, the harness
     mount line is preserved):
     ```ruby
     Rails.application.routes.draw do
       root "pull_requests#index"
       resources :pull_requests, only: [ :index, :create ]
       resources :reviews,       only: [ :index, :show ]
       resources :repositories
       mount Harness::Engine => "/harness"
     end
     ```

10. **Plan step 10 — Auth wiring.**
    - `app/controllers/application_controller.rb`:
      ```ruby
      class ApplicationController < ActionController::Base
        include BasicAuthProtected
      end
      ```
    - The harness's own auth (already in place from
      `plan-ruby-llm-harness.md`) is independent. The harness
      mount at `/harness` will challenge for `HARNESS_ADMIN_USER`
      / `HARNESS_ADMIN_PASSWORD`; the host app at `/pull_requests`
      etc. challenges for `REVIEWER_USER` / `REVIEWER_PASSWORD`.

11. **Plan step 11 — Layout.**
    - `app/views/layouts/application.html.erb`: replace the Rails
      8 default. Top nav with `link_to "PRs", pull_requests_path`,
      `link_to "Reviews", reviews_path`,
      `link_to "Repositories", repositories_path`,
      `link_to "Harness runs", "/harness/runs"` (or `harness.runs_path`
      if the engine exposes a route helper — check
      `bin/rails routes | grep harness`).
    - Use `<%= yield %>` inside a `<main>` tag. No JS, no Turbo
      Frames, no Stimulus. Plain ERB.

12. **Tests.** Three new controller test files plus
    `bin/rails test` green-light. The acceptance_criteria block
    enumerates the required test cases. Stub `GithubClient.new`
    in the index/create tests so no real network call happens.
    For `RepositoriesController#create` duplicate-row test, use
    the uniqueness validation, not a database constraint, to
    surface the error as a re-render.

## Risks

- **Auth on the harness mount vs. the host app.** Both are gated.
  A user who authenticates to the host app does NOT automatically
  pass the harness's challenge (different env vars, different
  realm). Document this in the layout's help text or README —
  the link to `/harness/runs` will challenge separately. This is
  intentional; the plan calls it out.
- **Turbo confirm dependency.** Rails 8 ships Turbo by default.
  The `data: { turbo_confirm: "..." }` attribute requires Turbo's
  JS to be loaded. If the layout omits `turbo_include_tags`, the
  confirm silently does nothing and the form submits immediately.
  Verify by including `%= turbo_include_tags %>` (or the new
  `importmap`-friendly variant) in the layout head.
- **Octokit::NotFound vs. Octokit::Unauthorized in the index.**
  Two distinct error classes. Render distinct flash messages so
  the operator can tell "this repo doesn't exist on GitHub" from
  "your token can't see it". The plan says "catches
  `Octokit::Error` and renders a flash" — split into
  `rescue_from Octokit::Unauthorized, Octokit::NotFound` for a
  targeted message, with a generic `rescue_from Octokit::Error`
  as the catch-all.
- **Review `head_sha` drift between index and create.** The form
  carries `head_sha` as a hidden field, so the user can click
  Review and a push happens between the index render and the
  click. Phase 3's job detects the drift and marks the review
  failed. The create controller must NOT re-fetch and reject —
  per the plan, "form carries them as hidden fields; we don't
  re-fetch the PR here to keep the create action fast and
  offline-friendly if GitHub is down".
- **N+1 in the index view.** If the view iterates over
  `repository.reviews` to render a "last reviewed PR" indicator,
  it can N+1. Either skip that indicator in this phase or use
  the `includes(:reviews)` already in the controller and avoid
  per-PR queries in the view.
- **Layout doesn't link to `/harness/runs` if engine route
  helper isn't loaded.** Prefer the literal path string
  (`/harness/runs`) over the named helper, since the engine's
  helper availability in the host app depends on
  `Harness::Engine.helpers` being mounted — it is, but the
  literal path is more robust.
- **Concurrent create + same PR.** The plan allows re-triggering
  (creates a new `Review` row). No de-duplication. Document it
  in the create flash ("Review queued — you'll see it on the
  Reviews page in a moment").

## Verification

```bash
# 1. Routes list shows the new endpoints
bin/rails routes | grep -E "pull_requests|reviews|repositories|root"
# expect: root, pull_requests#index/create, reviews#index/show,
#         repositories#full CRUD

# 2. Controller tests pass
bin/rails test test/controllers/

# 3. Full suite still green
bin/rails test

# 4. Boot dev server, visit in browser
bin/rails server
# visit http://localhost:3000/pull_requests — should render
# (with a flash if no GITHUB_TOKEN; with a list if token set)
```

Phase 5 will add the integration test that drives this end-to-end.

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build-hard` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
