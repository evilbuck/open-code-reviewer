---
date: 2026-06-13
domains: [rails, ruby_llm, gems, engines]
topics: [deprecation, migration, ruby_llm_1_7, ruby_llm_2_0, acts_as, active_record, railtie, warnings, test_helper, rake]
related:
  - .context/2026-06-13.ruby-llm-acts-as-deprecation/
  - .context/2026-06-12.ruby-llm-harness/
  - engines/harness/lib/harness/chat.rb
  - engines/harness/lib/harness/engine.rb
  - engines/harness/test/test_helper.rb
  - engines/harness/Rakefile
priority: medium
status: completed
subject: 2026-06-13.ruby-llm-acts-as-deprecation
artifacts:
  - .context/2026-06-13.ruby-llm-acts-as-deprecation/research-ruby-llm-acts-as-deprecation.md
  - .context/2026-06-13.ruby-llm-acts-as-deprecation/index.md
  - engines/harness/lib/harness/engine.rb
  - engines/harness/test/test_helper.rb
  - engines/harness/Rakefile
---

# Session: RubyLLM legacy `acts_as` deprecation fix + engine test runner fix

## Why

`bin/rails db:migrate` emitted the RubyLLM 1.7+ deprecation warning. While
researching, found a separate pre-existing bug: the engine's test_helper had a
broken `require_relative` path, so the 27 engine tests could not be run.

## Part 1 — RubyLLM `acts_as` deprecation

### Headline findings

- The warning comes from `ruby_llm-1.16.0/lib/ruby_llm/railtie.rb:32` and fires
  at Rails boot any time the gem is loaded with ActiveRecord and
  `config.use_new_acts_as` is left at its default of `false`. NOT triggered by
  any call site in this repo.
- Host app and engine have **zero** `acts_as_*` calls. `Harness::Chat` uses the
  modern non-AR API.
- 1.16.0 has three other deprecation sites (legacy callback names,
  `create_user_message`); none fire for us.
- At RubyLLM 2.0.0 the legacy railtie branch is removed entirely.

### Fix applied

`engines/harness/lib/harness/engine.rb` — 8-line initializer block, placed
right after `harness.append_migrations` and before `harness.prompt_loader`:

```ruby
initializer "harness.ruby_llm", before: "ruby_llm.active_record" do
  RubyLLM.configure { |c| c.use_new_acts_as = true }
end
```

`before:` is belt-and-suspenders — the `on_load :active_record` deferred
callback runs after `ActiveRecord` is loaded, by which time the flag is
already set. The hook just makes the ordering explicit.

### Verification (Part 1)

- `bin/rails db:migrate` — completes cleanly, no deprecation line.
- `bin/rails runner "puts RubyLLM.config.use_new_acts_as"` — prints `true`.
- `bin/rails test` → 52 runs, 190 assertions, 0 failures.

## Part 2 — Engine test_helper path bug

### What was wrong

`engines/harness/test/test_helper.rb:2` used
`require_relative "../../config/environment"`. From that file's directory
(`engines/harness/test/`), that resolves to `engines/config/environment` — a
non-existent path. The correct resolve is `engines/../../../config/environment`
→ `<repo>/config/environment` (the host's environment).

The engine's Rakefile was also broken: it set `APP_RAKEFILE` to a
non-existent `test/dummy/Rakefile` and tried to `load "rails/tasks/engine.rake"`,
so any `cd engines/harness && bundle exec rake …` invocation aborted with a
`LoadError`. The file never worked.

### Fix applied

1. `engines/harness/test/test_helper.rb:2` — `"../../config/environment"` →
   `"../../../config/environment"`.
2. `engines/harness/Rakefile` — replaced with a minimal `Rake::TestTask`-based
   file that scopes its pattern to the engine's test dir. No `APP_RAKEFILE` /
   no dummy app needed: the engine's test_helper loads the host's environment
   directly, so the engine shares the host's bundle.

### How to run engine tests

```bash
# from the host directory
bundle exec rake -f engines/harness/Rakefile test
# → 27 runs, 76 assertions, 0 failures
```

(Engine-only; do not prefix with `cd engines/harness &&` — that changes the
bundle context to the engine's gemspec, which doesn't include `bootsnap` and
the host's environment can't load. The `-f engines/harness/Rakefile` invocation
runs from the host's bundle.)

### Verification (Part 2)

- `bundle exec rake -f engines/harness/Rakefile test` → 27 runs, 76 assertions, 0 failures.
- `bin/rails test` → 52 runs, 190 assertions, 0 failures.
- Combined: 79 runs, 266 assertions, 0 failures. Matches the 2026-06-12
  close-out number exactly.

## What's deliberately out of scope

- `config.model_registry_class` and an AR-backed `Model` registry — only needed
  if we want the model registry stored in the DB instead of the gem's
  `models.json`. Current product does not need it.
- Persisting full conversation turns via `acts_as_chat` / `acts_as_message` —
  product decision, not a migration. Harness persists a flat `RunStep` per ask
  and that pattern is fine.
- A host-level `rake test:engine` shortcut. Possible future ergonomics; the
  `rake -f engines/harness/Rakefile test` invocation works fine and was the
  smaller diff.
- The engine's `gemspec` does not list `bootsnap` (it shouldn't — bootsnap is a
  host concern). Anyone who wants `cd engines/harness && bundle exec rake test`
  to work standalone would need to either add a dummy app under
  `engines/harness/test/dummy/` (the standard Rails engine pattern) or remove
  the bootsnap dependency from the host's `config/boot.rb`. Not needed for the
  current host-coupled engine setup.
