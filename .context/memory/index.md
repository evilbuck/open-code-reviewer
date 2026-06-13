# Memory index

This file is the entry point for session memory. Newest entries are at the top.
| Date       | Subject                              | Topics                                                | Status     |
| 2026-06-13 | 2026-06-13.llm-credential-adapter    | b-save, b-review, openai-api-key, review-checkpoint, follow-ups | completed |
|------------|--------------------------------------|-------------------------------------------------------|------------|
| 2026-06-13 | 2026-06-13.github-oauth-connect      | github-oauth, omniauth, turbo, cors, oauth-click-fix   | completed  |
| 2026-06-13 | 2026-06-13.github-oauth-connect      | github-oauth, active-record-encryption, callbacks, redirect-handler | completed  |
| 2026-06-13 | 2026-06-13.github-oauth-connect      | github-oauth, active-record-encryption, encryption-fix, redirect-handler | completed  |
| 2026-06-13 | 2026-06-13.github-oauth-connect      | b-save, github-oauth, oauth-flow-complete, server-restart | completed  |
| 2026-06-13 | 2026-06-13.github-oauth-connect      | b-phase, plan-phasing, github-oauth, omniauth, multi-user, sessions, partial-unique-index | active     |
| 2026-06-13 | 2026-06-13.ruby-llm-acts-as-deprecation | ruby_llm_1_7, deprecation, acts_as, railtie        | completed  |
| 2026-06-13 | 2026-06-12.ruby-llm-harness          | buck-workflow, b-build, phased-plan, manual-trigger   | active     |
| 2026-06-13 | 2026-06-12.ruby-llm-harness          | b-phase, plan-phasing, manual-trigger, octokit        | active     |
| 2026-06-12 | 2026-06-12.ruby-llm-harness          | rails-engine, ruby-llm, prompt-registry, workflow     | active     |

## Subjects

- **2026-06-13.llm-credential-adapter** — Fixed OpenAI API key errors on
  review jobs by adding a swappable credential adapter. Engine (OSS) exposes
  `Harness.config.credentials_provider` + `configure_ruby_llm!`; host
  (proprietary) owns `Credentials::Base` + `Credentials::RailsCredentials`
  under `app/credentials/`, wired at boot via `config/initializers/harness.rb`.
  Future multi-tenant encrypted-DB adapter subclasses `Credentials::Base` and
  swaps in via the initializer — no engine change. 95 tests green; boot
  smoke confirmed `RubyLLM.config.openai_api_key` populated from credentials.
  See `llm-credential-adapter-2026-06-13.md` and
  `docs/agents/llm-credential-adapter.md`.
  Reviewed 2026-06-13: pass with warnings (no blocking issues). 4 follow-ups
  parked in `.context/backlog/items/llm-credential-adapter-*.md` plus a
  latent zai-coding-plan provider registration bug. See
  `llm-credential-adapter-b-save-2026-06-13.md`.

- **2026-06-13.github-oauth-connect** — Multi-user GitHub OAuth flow that
  replaces the manual `owner`+`name` repo entry. 16 implementation
  steps, ~31 affected files (17 new + 14 modified). Phased into 5
  Ralph-ready phases (user model + session foundation → OmniAuth
  wiring + callback → connect flow → scope existing flows →
  disconnect + integration verify). All HARD dependencies, no
  parallel opportunities. Difficulty: 4 medium + 1 easy. See
  `github-oauth-phasing-2026-06-13.md`. Three plan risks closed
  during phasing: partial-unique indexes for `repositories.user_id`
  (works in both SQLite and PostgreSQL), `omniauth-rails_csrf_protection`
  gem for standard CSRF posture, and Rails 8 AR-encryption key
  auto-generation (no credentials setup; follow-up). Plan source:
  `plan-github-oauth-connect.md`; overview:
  `plan-github-oauth-connect-phases.md`.

- **2026-06-13.ruby-llm-acts-as-deprecation** — RubyLLM 1.7+ railtie warning
  ("legacy acts_as API deprecated, removed in 2.0") fires unconditionally at
  Rails boot. No host or engine model in this repo uses the AR macros, so the
  warning was a no-op today — but 2.0 removes the legacy railtie branch, so
  the flag `use_new_acts_as = true` had to be set in an initializer before
  upgrading. Fix applied 2026-06-13 in
  `engines/harness/lib/harness/engine.rb` (8-line initializer, runs
  `before: "ruby_llm.active_record"`). Verified: db:migrate silent, config
  flag `true`, 52 host tests green.
  See `research-ruby-llm-acts-as-deprecation.md` (full note: trigger site,
  codebase audit).
- **2026-06-12.ruby-llm-harness** — Rails-mountable engine wrapping Ruby LLM
  for prompt + workflow management. Two plans: (1) the harness MVP ships
  with code-first prompt registry (with DB override), linear workflow
  engine, run ledger with token/cost/latency capture, and a minimal
  Hotwire admin UI. 27 tests pass at commit `09984c1`. See
  `ruby-llm-harness-mvp-2026-06-12.md`. (2) the manual trigger interface
  is the host-app surface that consumes the harness; broken into 5
  phases (foundation → review + github client → workflow + job → UI →
  integration). See `manual-trigger-phasing-2026-06-13.md`. All 5 phases
  shipped 2026-06-13; final test count 79 runs (52 host + 27 engine),
  0 failures. See `manual-trigger-build-2026-06-13.md` (to be written).
