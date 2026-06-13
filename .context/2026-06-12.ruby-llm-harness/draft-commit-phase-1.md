## Title

feat(host): foundation for manual PR review (gem + Repository model)

## Body

Phase 1 of `.context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md`
(`.context/2026-06-12.ruby-llm-harness/phase-1-foundation.md`).

- Add `gem "octokit", "~> 9.0"` to the host Gemfile; `bundle install` resolves 9.2.0
- New `config/initializers/octokit.rb`: memoized `GITHUB_CLIENT` constant
  (`Octokit::Client.new(access_token: ENV["GITHUB_TOKEN"])`), sets optional
  `api_endpoint` from `GITHUB_API_BASE` for GitHub Enterprise, raises in
  production if the token is missing, warns in dev/test and defers the
  failure
- New migration `db/migrate/20260613000001_create_repositories.rb`:
  `owner:string`, `name:string`, `default_branch:string default "main"`,
  timestamps, unique index on `[owner, name]`
- New `app/models/repository.rb`: presence validations, scoped uniqueness,
  `scope :ordered`, `full_name` helper — `has_many :reviews` deferred to
  Phase 2 when the `Review` constant exists
- New `test/models/repository_test.rb`: 6 runs / 14 assertions covering
  validations, uniqueness, ordered scope, full_name

No controllers, views, routes, jobs, or workflow definitions are touched
in this phase. Engine's 27 tests still pass.

Refs: .context/2026-06-12.ruby-llm-harness/{plan-manual-trigger-interface,phase-1-foundation}.md
