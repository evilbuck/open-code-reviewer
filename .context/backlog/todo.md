# Active backlog

Items here are pickup-able units of work. Linked checkboxes reference the
backing file in `items/<slug>.md`. Archive lives in `archive/`.

## Active

- [ ] [Add invariant spec over `Harness::Config::PROVIDER_KEYS`](items/llm-credential-adapter-providers-invariant.md) — created 2026-06-13 from `b-review` warning #1.
- [ ] [Document `after_initialize` boot ordering in `config/initializers/harness.rb`](items/llm-credential-adapter-initializer-doc.md) — created 2026-06-13 from `b-review` warning #2.
- [ ] [Split `github_client.rb` diff-format fix into its own commit](items/github-client-diff-format-commit.md) — created 2026-06-13 from `b-review` warning #4.
- [ ] [Register `zai-coding-plan` as a RubyLLM provider](items/llm-zai-coding-plan-provider.md) — created 2026-06-13 from latent bug flagged in `b-review`.

## Recently completed

- [x] [GitHub OAuth — Phase 1: User model + session foundation](items/github-oauth-phase-1-user-foundation.md) — completed 2026-06-13.
- [x] [GitHub OAuth — Phase 2: OmniAuth wiring + callback](items/github-oauth-phase-2-omniauth-wiring.md) — completed 2026-06-13 after Turbo form fix + AR encryption keys + server restart.
- [x] [GitHub OAuth — Phase 3: Connect flow (repos list + selection)](items/github-oauth-phase-3-connect-flow.md) — completed 2026-06-13. Post-commit: pagination cap + test coverage.
- [x] [GitHub OAuth — Phase 4: Scope existing flows to current_user](items/github-oauth-phase-4-scope-existing.md) — completed 2026-06-13.
- [x] [GitHub OAuth — Phase 5: Disconnect + integration verification](items/github-oauth-phase-5-disconnect-verify.md) — completed 2026-06-13.

## Archived items

- [Ruby LLM Harness MVP](items/ruby-llm-harness-mvp.md) — completed 2026-06-12
- [Manual Trigger Interface](items/manual-trigger-interface.md) — 5 phases, completed 2026-06-13
- [GitHub OAuth + repo connection (parent)](items/github-oauth-connect.md) — superseded by the 5 phase items above; archived
