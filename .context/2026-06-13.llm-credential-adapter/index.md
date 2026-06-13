---
status: completed
date: 2026-06-13
updated: 2026-06-13
subject: 2026-06-13.llm-credential-adapter
---

# 2026-06-13.llm-credential-adapter

## Summary

Fixed "OpenAI API key" errors on `TriggerReviewJob` by adding a swappable
credential adapter inside the harness engine and a host-side implementation
that reads `Rails.application.credentials.llm.*`. Boot wiring pushes the
resolved key into `RubyLLM.config.openai_api_key` so `RubyLLM.chat` finds it
without a per-call argument. Plus: a small Anthropic-compatible provider class
for MiniMax registered at boot (regression test for an earlier `attr: :openai`
clobber bug).

## Status

Completed + reviewed. 95 tests, 318 assertions, 0 failures. Boot smoke
confirms `RubyLLM.config.openai_api_key` is populated.

## Artifacts in this subject

- `index.md` — this file
- `.context/memory/llm-credential-adapter-2026-06-13.md` — work record
  (design decision, TDD process, gotchas, follow-ups).
- `.context/memory/llm-credential-adapter-b-save-2026-06-13.md` — b-save
  checkpoint after `/b-review` of the adapter work.

## Reviews

- `b-review` (this turn): pass with warnings. No blocking issues, no
  `iterate-*.md` produced. See b-save memory for the four warnings.

## Open backlog (created by this b-save)

Hardening items from the review, parked as low-priority follow-ups:

- [ ] [Add invariant spec over `Harness::Config::PROVIDER_KEYS`](../../backlog/items/llm-credential-adapter-providers-invariant.md)
  — assert every `attr` is unique and matches its provider id, locking in
  the minimax-attr fix.
- [ ] [Document `after_initialize` boot-ordering assumption in
  `config/initializers/harness.rb`](../../backlog/items/llm-credential-adapter-initializer-doc.md)
  — single-line comment in the initializer.
- [ ] [Split `github_client.rb` fix-up into its own commit](../../backlog/items/github-client-diff-format-commit.md)
  — `client.patch` → `client.pull_request(..., accept: ".diff")` is in the
  same working tree as the credential work but is unrelated.

## Latent bug (out of scope for this fix)

- [ ] [Register `zai-coding-plan` as a RubyLLM provider](../../backlog/items/llm-zai-coding-plan-provider.md)
  — `:minimax` is registered via the new engine initializer; the
  `zai-coding-plan` provider id has no custom class. Currently dormant
  because the only workflow uses `openai/gpt-5.2`.
