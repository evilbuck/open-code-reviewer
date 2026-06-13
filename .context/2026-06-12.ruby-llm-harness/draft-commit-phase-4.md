## Title

feat(host): UI surface for manual PR review (controllers + views + auth)

## Body

Phase 4 of `.context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md`
(`.context/2026-06-12.ruby-llm-harness/phase-4-ui-controllers-views.md`).

- New `app/controllers/concerns/basic_auth_protected.rb`:
  ActiveSupport::Concern with `before_action :authenticate_via_basic!`.
  Production-only HTTP Basic gated by `REVIEWER_USER` / `REVIEWER_PASSWORD`;
  returns 503 if either is missing; uses
  `ActiveSupport::SecurityUtils.secure_compare` with `&` (no short-circuit)
- `app/controllers/application_controller.rb`: include
  `BasicAuthProtected`
- New `app/controllers/pull_requests_controller.rb`:
  `#index` — `Repository.ordered.includes(:reviews)`, calls
  `GithubClient.new.list_open_pull_requests` per repo, groups results
  by repo, renders a form per PR with hidden fields
  (`repository_id, pr_number, pr_title, pr_url, head_sha, base_sha`).
  `rescue_from` for `Octokit::Unauthorized`, `Octokit::NotFound`, and
  generic `Octokit::Error` with distinct flash messages
  `#create` — builds a `Review` from form params (no re-fetch),
  saves with `status: "pending"`, enqueues
  `TriggerReviewJob.perform_later`, redirects to `reviews_path`
- New `app/controllers/reviews_controller.rb`:
  `#index` — `Review.recent.limit(50)`
  `#show` — review metadata, conditional link to
  `/harness/runs/<harness_run_id>` (only when present)
- New `app/controllers/repositories_controller.rb`: full CRUD
  (`index, new, create, destroy`); `repository_params` permits
  `owner/name/default_branch`; destroy uses
  `data: { turbo_confirm: "..." }`
- New views:
  - `app/views/pull_requests/index.html.erb` (PRs grouped by repo, Review form per PR)
  - `app/views/reviews/index.html.erb` (table with status badges + summary preview)
  - `app/views/reviews/show.html.erb` (metadata + conditional harness link)
  - `app/views/repositories/{index,new,_form}.html.erb` (list + form + partial)
  - `app/views/layouts/application.html.erb` replaced: top nav
    (PRs / Reviews / Repositories / Harness runs), flash rendering,
    `turbo_include_tags`
- `config/routes.rb`:
  - `root "pull_requests#index"`
  - `resources :pull_requests, only: [:index, :create]`
  - `resources :reviews,       only: [:index, :show]`
  - `resources :repositories` (full CRUD)
  - `mount Harness::Engine => "/harness"` preserved
- New controller tests:
  - `test/controllers/pull_requests_controller_test.rb` (4 tests)
  - `test/controllers/reviews_controller_test.rb` (3 tests)
  - `test/controllers/repositories_controller_test.rb` (5 tests)

Test counts: host 50 + engine 27 = 77 runs, 244 assertions, 0 failures.

Refs: .context/2026-06-12.ruby-llm-harness/{plan-manual-trigger-interface,phase-4-ui-controllers-views}.md
