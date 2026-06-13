---
date: 2026-06-13
domains: [rails, ruby_llm, engines, credentials, security]
topics: [credentials, adapter-pattern, ruby_llm, openai-api-key, harness, multi-tenant, oauth]
related:
  - engines/harness/lib/harness/config.rb
  - app/credentials/credentials/base.rb
  - app/credentials/credentials/rails_credentials.rb
  - config/initializers/harness.rb
  - docs/agents/llm-credential-adapter.md
priority: high
status: completed
subject: 2026-06-13.llm-credential-adapter
artifacts:
  - docs/agents/llm-credential-adapter.md
---

# LLM credential adapter (OpenAI API key errors on review jobs)

## Problem

`TriggerReviewJob` ran harness workflows that call `RubyLLM.chat`, but every
call failed with an OpenAI API key error. Root cause: the harness engine read
provider keys only from `ENV` (`OPENAI_API_KEY`, unset), and nothing ever
pushed keys into `RubyLLM.configure`. The user's key was present at
`Rails.application.credentials.llm.openai_api_key` but never read.

## Decision: adapter pattern, engine/host ownership boundary

- **Engine (open source)** ships only a swappable contract:
  `Harness.config.credentials_provider` (any object answering `api_key(id)` +
  `api_base(id)`) and `Harness::Config#configure_ruby_llm!` that pushes
  resolved keys into `RubyLLM.configure`. Built-in `EnvCredentials` default +
  `NullCredentials` fallback so the engine still works standalone.
- **Host app (proprietary)** owns adapter implementations under
  `app/credentials/`: `Credentials::Base` (abstract) and
  `Credentials::RailsCredentials` (reads `credentials.llm.*`). The future
  multi-tenant encrypted-DB adapter subclasses `Credentials::Base` here and
  swaps in via `config/initializers/harness.rb`. No engine change required.
- `ExtractionSeamTest` still passes: the engine references no host constants
  (`Rails.application.credentials` lives only in the host adapter).

## Provider → credential mapping

Mirror of `Harness::Config::PROVIDER_KEYS` env names, lowercased:
`openai → llm.openai_api_key`, `minimax → llm.minimax_api_key` (+ optional
`*_api_base` for OpenAI-compatible providers).

## Process (TDD)

Engine contract first (6 tests, green), then host adapter red→green (6 tests),
then boot-wiring red→green (3 integration tests). Full suite: 95 runs, 0
failures. Boot smoke test confirmed credentials → adapter → `Harness.config` →
`RubyLLM.config.openai_api_key` all match (`sk-proj-MSCd…`).

## Gotchas

- Tests that mutate the global `Harness.config` must snapshot+restore
  `credentials_provider` and `refresh_providers!` in teardown; using
  `Harness.reset_config!` wipes the boot-wired adapter and contaminates
  later tests (the initializer runs once at boot, not per-test).
- `Rails.application.credentials.llm` is an `ActiveSupport::OrderedOptions`
  (symbol/string access); injected test Hashes are symbol-keyed. The adapter's
  `lookup` tries `name.to_sym`, `name.to_s`, then `name` to cover both.

## Verification

- `bin/rails test` → 95 runs, 318 assertions, 0 failures.
- Boot: `RubyLLM.config.openai_api_key[0,12] == "sk-proj-MSCd"` (was empty
  before).

## Follow-ups

- Multi-tenant encrypted-DB adapter (subclass `Credentials::Base`, swap in
  initializer).
- Latent separate bug: harness provider ids `minimax` / `zai-coding-plan` are
  not registered RubyLLM providers; `Harness::Chat#perform_chat` passes them
  as `provider:` and would fail at chat time. Current workflows only use
  `openai/gpt-5.2`, so out of scope here.
