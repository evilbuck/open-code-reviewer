---
status: completed
date: 2026-06-13
subject: 2026-06-13.ruby-llm-acts-as-deprecation
slug: ruby-llm-acts-as-deprecation
type: research
completed: 2026-06-13
---

# Subject: RubyLLM legacy `acts_as` deprecation research

Triggered by the deprecation warning that appears at every Rails boot:

```
!!! RubyLLM's legacy acts_as API is deprecated and will be removed in RubyLLM 2.0.0.
Please consult the migration guide at https://rubyllm.com/upgrading-to-1-7/
```

## Artifacts

- [research-ruby-llm-acts-as-deprecation.md](research-ruby-llm-acts-as-deprecation.md)
  — full research note: trigger site in gem source, codebase audit, version
  constraints, what the migration actually changes. Fix applied 2026-06-13
  (see Verification section).

## Findings in one paragraph

The warning fires unconditionally at Rails boot for any app that loads
`ruby_llm ≥ 1.7` with ActiveRecord, regardless of whether the app uses the AR
macros. Our host app and engine **do not** call any `acts_as_*` method, so the
warning is currently a no-op for us — but at RubyLLM 2.0.0 the legacy branch
of `lib/ruby_llm/railtie.rb` is removed entirely, so apps that have not opted
in will not boot against 2.x. The fix is one line in a Rails initializer:
`RubyLLM.configure { |c| c.use_new_acts_as = true }`. Safe to set now even
without the AR macros — it only changes which module the railtie mixes into
`ActiveRecord::Base`.

## Status

`completed` — 2026-06-13. Fix landed in `engines/harness/lib/harness/engine.rb`:
added an 8-line `initializer "harness.ruby_llm", before: "ruby_llm.active_record"`
block that calls `RubyLLM.configure { |c| c.use_new_acts_as = true }`. Verified:
`db:migrate` no longer warns, runner prints `true` for the config flag, all 52
host tests still pass.
