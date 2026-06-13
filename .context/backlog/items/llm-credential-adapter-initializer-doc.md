---
title: Document after_initialize boot ordering in config/initializers/harness.rb
status: active
priority: low
created: 2026-06-13
updated: 2026-06-13
completed: null
related:
  - config/initializers/harness.rb
  - engines/harness/lib/harness/config.rb
---

# Document `after_initialize` boot ordering

## Source

`/b-review` (2026-06-13) of the LLM credential adapter work — warning #2.
Subject: `2026-06-13.llm-credential-adapter`.

## Problem

`Harness.config.configure_ruby_llm!` runs in
`Rails.application.config.after_initialize`. This means `Harness.config.providers`
is empty for any test that runs **before** `after_initialize` fires. In
`bin/rails test` (full suite) it fires at boot, so all 95 tests pass — but
isolated single-file runs and any future code that reads `providers[]`
before the after-init block need to know the order is load-bearing.

## Proposed change

One-line comment in `config/initializers/harness.rb`:

```ruby
# runs at after_initialize so the host's Credentials::RailsCredentials is
# available; tests that need the populated providers hash must run after
# Rails boots (the integration test relies on this).
```

## Acceptance

- Comment added.
- All 95 tests still pass.
