---
date: 2026-06-13
domains:
  - rails
  - ruby_llm
  - engines
  - credentials
  - testing
topics:
  - b-save
  - llm-credential-adapter
  - b-review
  - openai-api-key
  - review-checkpoint
  - follow-ups
related:
  - .context/2026-06-13.llm-credential-adapter/index.md
  - .context/memory/llm-credential-adapter-2026-06-13.md
  - .context/backlog/items/llm-credential-adapter-providers-invariant.md
  - .context/backlog/items/llm-credential-adapter-initializer-doc.md
  - .context/backlog/items/github-client-diff-format-commit.md
  - .context/backlog/items/llm-zai-coding-plan-provider.md
priority: medium
status: completed
subject: 2026-06-13.llm-credential-adapter
artifacts:
  - engines/harness/lib/harness/config.rb
  - engines/harness/lib/harness/engine.rb
  - engines/harness/lib/harness/providers/minimax.rb
  - app/credentials/credentials/base.rb
  - app/credentials/credentials/rails_credentials.rb
  - config/initializers/harness.rb
  - docs/agents/llm-credential-adapter.md
---

# b-save: LLM credential adapter — review checkpoint

## Work completed in this Buck unit

`/b-build` then `/b-review` of the LLM credential adapter refactor:

- Engine (open source) — swappable `Harness.config.credentials_provider`
  contract; `configure_ruby_llm!` pushes resolved keys into
  `RubyLLM.config`; built-in `EnvCredentials` default + `NullCredentials`
  fallback; `PROVIDER_KEYS[:minimax]` now correctly declares
  `attr: :minimax` (no longer clobbers `openai_api_key`).
- Host (proprietary) — `app/credentials/credentials/base.rb`
  (`NotImplementedError` contract) +
  `app/credentials/credentials/rails_credentials.rb` (reads
  `Rails.application.credentials.llm.*`).
- Boot wiring — `config/initializers/harness.rb` plugs
  `Credentials::RailsCredentials` into `Harness.config` and calls
  `configure_ruby_llm!`.
- MiniMax provider class — `engines/harness/lib/harness/providers/minimax.rb`
  subclasses `RubyLLM::Providers::Anthropic`, registered at boot via
  `Harness::Engine#harness.minimax_provider` initializer.
- Docs — `docs/agents/llm-credential-adapter.md` (104 lines), README
  updated, memory note in `.context/memory/llm-credential-adapter-2026-06-13.md`.

## Review outcome

**Pass with warnings.** No blocking issues; no `iterate-*.md` produced.

## Verification (current state evidence)

- `bin/rails test` → 95 runs, 318 assertions, 0 failures, 0 errors, 0 skips.
- `bin/rails runner` boot smoke:
  `Harness.config.credentials_provider.class == Credentials::RailsCredentials`,
  `RubyLLM.config.openai_api_key[0,12] == "sk-proj-MSCd"`,
  `Harness.config.providers.keys == [:openai, :xai, :minimax, :openrouter, :"zai-coding-plan"]`.
- Engine references no host constants — `grep -R Rails.application.credentials
  engines/harness/lib` returns zero matches.

## Backlog items created (this b-save)

Four items, all `priority: low` hardening or follow-up:

1. `llm-credential-adapter-providers-invariant.md` — invariant spec over
   the whole `PROVIDER_KEYS` table to lock in the minimax-attr fix.
2. `llm-credential-adapter-initializer-doc.md` — comment in
   `config/initializers/harness.rb` explaining the `after_initialize`
   boot-ordering assumption.
3. `github-client-diff-format-commit.md` — split the unrelated
   `app/services/github_client.rb` `client.patch` → `pull_request(..., diff)`
   change into its own commit before committing the adapter work.
4. `llm-zai-coding-plan-provider.md` — latent bug: provider id
   `zai-coding-plan` has no registered RubyLLM provider class. Dormant
   because the only workflow uses `openai/gpt-5.2`.

## Cross-reference stitching

No `plan-*.md` or `spec-*.md` exists in the subject folder (the
adapter work was an unphased hotfix), so no `memory:` arrays to
back-fill. The b-save memory file's `related:` and `artifacts:`
fields point to every artifact this work touched.

## Out of scope / unrelated changes in the same working tree

- `app/services/github_client.rb` + `test/services/github_client_test.rb` —
  switches from `client.patch` (which doesn't exist on Octokit) to
  `client.pull_request(..., accept: "application/vnd.github.v3.diff")`.
  Has its own test, but is unrelated to the credential work. Flagged in
  backlog item #3.

## User goal check

The active subject has no plan or brainstorm artifact (just an
unphased hotfix), so there is no plan-level `## User Goal` section
to verify. The implicit user goal — "fix OpenAI API key errors on
review jobs; key is at `llm.openai_api_key`" — is met: boot
wiring is in place, smoke confirms the key prefix, full test
suite is green.

## Next

User can run `/b-commit` to commit the working tree. The commit
message should call out the credential-adapter scope and explicitly
note the unrelated `github_client.rb` fix-up (or split them first per
backlog item #3).
