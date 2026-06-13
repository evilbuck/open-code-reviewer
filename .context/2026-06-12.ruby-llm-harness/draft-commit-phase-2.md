## Title

feat(host): Review model + GithubClient service for manual PR review

## Body

Phase 2 of `.context/2026-06-12.ruby-llm-harness/plan-manual-trigger-interface.md`
(`.context/2026-06-12.ruby-llm-harness/phase-2-review-github-client.md`).

- New migration `db/migrate/20260613000002_create_reviews.rb`: `repository_id`
  (FK → repositories), `pr_number`, `pr_title`, `pr_url`, `head_sha`,
  `base_sha`, `status` (default `"pending"`), `harness_run_id` (integer,
  no FK — cross-engine boundary), `summary`, `error_message`,
  `started_at`, `finished_at`, timestamps; composite index on
  `[repository_id, pr_number, created_at]`
- New `app/models/review.rb`: `belongs_to :repository`, presence +
  numericality validations, status whitelist, scopes (`recent`,
  `running`, `succeeded`, `failed`), predicate methods, state-machine
  transitions (`mark_running!`, `mark_succeeded!`, `mark_failed!`) with
  `Review::AlreadyTerminal` guard; `duration_ms` helper
- `app/models/repository.rb`: add `has_many :reviews, dependent: :destroy`
- New `app/services/github_client.rb`: plain Ruby class wrapping
  `Octokit::Client` (memoized, per-instance). Methods
  `list_open_pull_requests`, `pull_request`, `pull_request_diff`, `ping`.
  Octokit errors propagate — controller and job catch them in later
  phases. PR responses are mapped to OpenStruct with
  `number/title/html_url/head_sha/base_sha`
- New `test/models/review_test.rb`: 20 runs covering validations, status
  whitelist, scopes on 4 records, transition methods, terminal-state
  guard, error message truncation
- New `test/services/github_client_test.rb`: 4 runs stubbing
  `Octokit::Client.new` at the class level; each of the 4 service
  methods exercised
- New `test/models/repository_test.rb` (Phase 1) still green

Test counts: host 30 runs / 85 assertions + engine 27 runs / 76 assertions,
0 failures, 0 errors. No controllers, views, routes, jobs, or workflow
definitions touched.

Refs: .context/2026-06-12.ruby-llm-harness/{plan-manual-trigger-interface,phase-2-review-github-client}.md
