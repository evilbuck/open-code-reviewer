---
title: Register zai-coding-plan as a RubyLLM provider
status: active
priority: low
created: 2026-06-13
updated: 2026-06-13
completed: null
related:
  - engines/harness/lib/harness/engine.rb
  - engines/harness/lib/harness/providers/minimax.rb
  - engines/harness/lib/harness/config.rb
---

# Register `zai-coding-plan` as a RubyLLM provider

## Source

`/b-review` (2026-06-13) of the LLM credential adapter work — latent bug
flagged in the work-record memory. Subject:
`2026-06-13.llm-credential-adapter`.

## Problem

`Harness::Config::PROVIDER_KEYS["zai-coding-plan"]` is registered with
`adapter: :openai` and an `env_key: "ZAI_API_KEY"`. The new engine
initializer only registers `Harness::Providers::Minimax` under
`:minimax`. If a workflow step ever uses `provider: :"zai-coding-plan"`
(or a model like `"zai-coding-plan/..."`), `RubyLLM::Provider.resolve`
will raise because the slug is not registered.

Currently dormant: the only workflow (`review_diff`) uses
`openai/gpt-5.2`, so this never trips.

## Proposed change

Two options, pick whichever is cheaper:

1. If RubyLLM's built-in OpenAI-compat path already handles arbitrary
   base URLs and headers, just leave the engine's
   `PROVIDER_KEYS["zai-coding-plan"]` entry as-is and document the
   constraint ("set the env keys, the provider class is built in").
2. If not, add a `Harness::Providers::ZaiCodingPlan` class mirroring
   `Minimax` (Anthropic-shaped or OpenAI-shaped, depending on Z.AI's
   API) and register it at boot.

Currently no work is needed because the OpenAI-compat path covers the
base case. Promote to medium priority the first time a workflow uses
this provider.

## Acceptance

- Decision documented in the engine README or `docs/agents/`.
- A test that pins the chosen behavior (either "openai-compat works
  out of the box" or "custom class is registered and resolves").
