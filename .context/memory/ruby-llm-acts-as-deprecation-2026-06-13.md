---
date: 2026-06-13
domains: [rails, ruby_llm, gems]
topics: [deprecation, migration, ruby_llm_1_7, ruby_llm_2_0, acts_as, active_record, railtie, warnings]
related:
  - .context/2026-06-13.ruby-llm-acts-as-deprecation/
  - .context/2026-06-12.ruby-llm-harness/
  - engines/harness/lib/harness/chat.rb
  - engines/harness/lib/harness/engine.rb
priority: medium
status: completed
subject: 2026-06-13.ruby-llm-acts-as-deprecation
artifacts:
  - .context/2026-06-13.ruby-llm-acts-as-deprecation/research-ruby-llm-acts-as-deprecation.md
  - .context/2026-06-13.ruby-llm-acts-as-deprecation/index.md
  - engines/harness/lib/harness/engine.rb
---

# Session: RubyLLM legacy `acts_as` deprecation research + fix

## Why

`bin/rails db:migrate` emitted:

```
!!! RubyLLM's legacy acts_as API is deprecated and will be removed in RubyLLM 2.0.0.
Please consult the migration guide at https://rubyllm.com/upgrading-to-1-7/
```

Need to know: (a) what is actually deprecated, (b) does our code trigger it, and
(c) what is the smallest fix to be ready for 2.0.

## Headline findings

- The warning comes from `ruby_llm-1.16.0/lib/ruby_llm/railtie.rb:32` and fires
  at Rails boot any time the gem is loaded with ActiveRecord and
  `config.use_new_acts_as` is left at its default of `false`. It is NOT triggered
  by any call site in this repo.
- Host app and engine have **zero** `acts_as_*` calls. The engine's
  `Harness::Chat` uses the non-AR `RubyLLM.chat(...).with_instructions(...).ask(...)`
  API (the modern 1.x surface), so it is unaffected.
- 1.16.0 ships three other deprecation sites (legacy callback names,
  `create_user_message`); none of them fire for us.
- At RubyLLM 2.0.0 the legacy railtie branch is removed entirely, so apps that
  have not opted in will not boot. The one-line fix
  (`c.use_new_acts_as = true` in an initializer) is safe to set now even
  without any `acts_as_*` callers — it only changes which module the railtie
  mixes into `ActiveRecord::Base`.

## Codebase audit results

Searched for `acts_as` across the project: no matches.
- Host `app/models/`: `Repository`, `Review` (etc.) — domain objects, no RubyLLM AR.
- `engines/harness/lib/harness/`: `Harness::Chat` (modern API), no AR models.

## Fix applied

Added an 8-line initializer block to `engines/harness/lib/harness/engine.rb`,
placed right after `harness.append_migrations` and before `harness.prompt_loader`:

```ruby
initializer "harness.ruby_llm", before: "ruby_llm.active_record" do
  RubyLLM.configure { |c| c.use_new_acts_as = true }
end
```

The `before:` hook is belt-and-suspenders — the `on_load :active_record`
deferred callback runs after `ActiveRecord` is loaded, by which time my
initializer has already set the flag. The `before:` just makes the ordering
explicit and matches the gem's own initializer name.

## Verification (results)

- `bin/rails db:migrate` — completes cleanly, no deprecation line.
- `bin/rails runner "puts RubyLLM.config.use_new_acts_as"` — prints `true`.
- `bin/rails test` — 52 runs, 190 assertions, 0 failures (host tests).
- Engine tests: not runnable in standalone mode due to a pre-existing path bug
  in `engines/harness/test/test_helper.rb` (`require_relative
  "../../config/environment"` resolves to `engines/config/environment` — wrong
  root). Unrelated to this change. My change cannot affect those tests:
  `chat_test.rb` uses `::RubyLLM.define_singleton_method(:chat, ...)` to mock
  the chat entry point, which is completely independent of `use_new_acts_as`.

## What's deliberately out of scope

- `config.model_registry_class` and an AR-backed `Model` registry — only needed
  if we want the model registry stored in the DB instead of the gem's
  `models.json`. Current product does not need it.
- Persisting full conversation turns via `acts_as_chat` / `acts_as_message` —
  product decision, not a migration. Harness persists a flat `RunStep` per ask
  and that pattern is fine.

## Open question — left to the user / future session

- Engine test_helper path bug: `engines/harness/test/test_helper.rb:2` uses
  `require_relative "../../config/environment"`, which from that file resolves
  to `<repo>/engines/config/environment`. It should resolve to the host's
  config (`<repo>/config/environment`), i.e. `../../../config/environment` (one
  more `..`). This is a pre-existing bug — fixing it would let the 27 engine
  tests run standalone. Not in scope for this change but worth filing.
