---
title: Add invariant spec over Harness::Config::PROVIDER_KEYS
status: active
priority: low
created: 2026-06-13
updated: 2026-06-13
completed: null
related:
  - engines/harness/lib/harness/config.rb
  - engines/harness/test/services/harness/config_minimax_test.rb
---

# Add invariant spec over `Harness::Config::PROVIDER_KEYS`

## Source

`/b-review` (2026-06-13) of the LLM credential adapter work — warning #1.
Subject: `2026-06-13.llm-credential-adapter`.

## Problem

The minimax-attr-clobbers-openai bug was real, and the fix is locked in by
three targeted tests across two files. But there's no spec that walks the
whole `PROVIDER_KEYS` table asserting each `attr` is unique and matches its
provider id. A future PR that flips `minimax[:attr]` back to `:openai` would
only be caught when something else happens to assert it.

## Proposed change

Add one test in `engines/harness/test/services/harness/config_test.rb`:

```ruby
test "PROVIDER_KEYS attrs are unique and match provider ids" do
  attrs = Harness::Config::PROVIDER_KEYS.values.map { |s| s[:attr] }
  assert_equal attrs.uniq, attrs, "PROVIDER_KEYS attrs must be unique"
  Harness::Config::PROVIDER_KEYS.each do |id, spec|
    assert_equal id, spec[:attr],
      "provider #{id} must declare its own attr (got #{spec[:attr]})"
  end
end
```

`Harness::Config::PROVIDER_KEYS["zai-coding-plan"]` declares
`attr: :openai` (intentionally — the engine uses the OpenAI adapter class for
Z.AI, not a custom one), so the equality assertion needs to allow
`"zai-coding-plan" → :openai` as a known exception. The simpler shape is
"each non-OpenAI provider has its own attr; OpenAI and zai-coding-plan share
`:openai`."

## Acceptance

- New test passes against current code.
- Reverts to the pre-fix `attr: :openai` for `:minimax` cause the test to
  fail with a clear message.
