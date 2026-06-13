---
status: completed
date: 2026-06-13
subject: 2026-06-13.ruby-llm-acts-as-deprecation
type: research
slug: ruby-llm-acts-as-deprecation
domains: [rails, ruby_llm, gems, engines]
topics: [deprecation, migration, ruby_llm_1_7, ruby_llm_2_0, acts_as, active_record, railtie, test_helper, rake]
related:
  - .context/2026-06-12.ruby-llm-harness/
  - engines/harness/lib/harness/chat.rb
  - engines/harness/lib/harness/engine.rb
  - engines/harness/test/test_helper.rb
  - engines/harness/Rakefile
priority: medium
artifacts:
  - engines/harness/lib/harness/engine.rb
  - engines/harness/test/test_helper.rb
  - engines/harness/Rakefile
---

# Research: RubyLLM legacy `acts_as` deprecation

## TL;DR

- The warning fires **at Rails boot** for any app that loads `ruby_llm >= 1.7` with
  Rails + ActiveRecord. It is not triggered by code in this repo.
- This repo's host app and engine do **not** call any `acts_as_*` macro. The warning
  is currently a no-op for us.
- At RubyLLM 2.0.0 the legacy code path will be **removed from the railtie entirely**
  (no `else` branch), so apps that have not set `use_new_acts_as = true` will not boot
  against 2.x.
- The fix is one line in a Rails initializer: `c.use_new_acts_as = true`. It is
  safe to set now even though we don't use the macros — it switches which AR module
  the railtie mixes in and silences the warning.

## Trigger site (source-verified)

`ruby_llm-1.16.0/lib/ruby_llm/railtie.rb` lines 17–36:

```ruby
initializer 'ruby_llm.active_record' do
  ActiveSupport.on_load :active_record do
    require 'ruby_llm/active_record/payload_helpers'
    require 'ruby_llm/active_record/chat_methods'
    require 'ruby_llm/active_record/model_methods'
    require 'ruby_llm/active_record/tool_call_methods'
    require 'ruby_llm/active_record/tool_call_methods'

    if RubyLLM.config.use_new_acts_as
      require 'ruby_llm/active_record/acts_as'
      ::ActiveRecord::Base.include RubyLLM::ActiveRecord::ActsAs
    else
      require 'ruby_llm/active_record/acts_as_legacy'
      ::ActiveRecord::Base.include RubyLLM::ActiveRecord::ActsAsLegacy

      RubyLLM.deprecator.warn(
        "\n!!! RubyLLM's legacy acts_as API is deprecated and will be removed in RubyLLM 2.0.0. " \
        "Please consult the migration guide at https://rubyllm.com/upgrading-to-1-7/\n"
      )
    end
  end
end
```

`use_new_acts_as` defaults to `false` (`configuration.rb:52`), so any host that boots
Rails + ActiveRecord + ruby_llm ≥ 1.7 without configuring it sees this warning — even if
no model calls `acts_as_*`.

## Versions in this project

- Locked: `gem "ruby_llm", "~> 1.0"` (`Gemfile:39`).
- Installed: `ruby_llm (1.16.0)` (`Gemfile.lock:330`).
- The deprecation was introduced in 1.7; 1.16 inherits it.
- Removal: 2.0.0. `~> 1.0` allows any 1.x, so a 2.x bump will require an explicit
  major version bump in the Gemfile.

## Codebase audit — does anything depend on the legacy API?

Searched host + engine for `acts_as`: **no matches**.

- Host models (`app/models/`) are domain objects (`Repository`, `Review`, ...). None
  touch RubyLLM directly.
- Engine `Harness::Chat` (`engines/harness/lib/harness/chat.rb`) uses the
  non-AR `RubyLLM.chat(model:, provider:).with_instructions(...).ask(...)` API.
  That is the **modern** 1.x surface and is unaffected by the deprecation.
- No engine model is decorated with `acts_as_chat` / `acts_as_message` /
  `acts_as_model` / `acts_as_tool_call`.

Three other deprecation sites exist in 1.16.0; none fire for us:

| File:line | Warning | Fires for this repo? |
|---|---|---|
| `lib/ruby_llm/railtie.rb:32` | Legacy `acts_as` API | Yes — on every boot |
| `lib/ruby_llm/chat.rb:310` | Legacy callback name (e.g. `on_end_message` vs additive form) | No — we don't register callbacks |
| `lib/ruby_llm/active_record/acts_as_legacy.rb:225` | `create_user_message` vs `add_message(role:, content:)` | No — we don't use the AR chat API |

## What the migration actually is

The "legacy" macros were the original RubyLLM AR integration (0.x era): they used
`message_class: 'Message'` style, accepted foreign-key strings, and stored messages
on the chat model. The "new" macros (1.7+) use **association parameters** —
`messages: :messages`, `model: :model`, etc. — and wire up the corresponding
`has_many` / `belongs_to` automatically.

Illustrative, from `lib/ruby_llm/active_record/acts_as.rb:18-51`:

```ruby
def acts_as_chat(messages: :messages, message_class: nil, messages_foreign_key: nil,
                 model: :model, model_class: nil, model_foreign_key: nil)
  include RubyLLM::ActiveRecord::ChatMethods
  class_attribute :messages_association_name, :model_association_name, :message_class, :model_class
  self.messages_association_name = messages
  self.model_association_name    = model
  self.message_class = (message_class || messages.to_s.classify).to_s
  self.model_class   = (model_class   || model.to_s.classify).to_s

  has_many messages, -> { order(created_at: :asc) },
           class_name: self.message_class, foreign_key: messages_foreign_key, dependent: :destroy
  belongs_to model, class_name: self.model_class, foreign_key: model_foreign_key, optional: true
  # ...
end
```

Equivalent legacy (paraphrased from `acts_as_legacy.rb:13-24`):

```ruby
def acts_as_chat(message_class: 'Message', tool_call_class: 'ToolCall')
  include ChatLegacyMethods
  @message_class = message_class.to_s
  @tool_call_class = tool_call_class.to_s
  # ... (no has_many/belongs_to wiring; legacy methods look up by class name string)
end
```

Key differences for someone migrating a real consumer:
- New API expects an `ApplicationRecord` for `Message` (not just any class with that
  name); the macro wires the `has_many`/`belongs_to` for you.
- New API needs a `Model` (or `config.model_registry_class`) AR model with
  `acts_as_model` if you want the model registry stored in the DB instead of the
  shipped `models.json`.
- Includes a generator `rails generate ruby_llm:upgrade_to_v1_7` that rewrites
  `acts_as_chat` declarations in `app/models/*.rb` and injects
  `config.use_new_acts_as = true` into the initializer. See
  `lib/generators/ruby_llm/upgrade_to_v1_7/upgrade_to_v1_7_generator.rb`.

## Fix applied (Part 1)

**Required for 2.0 compatibility:** set `config.use_new_acts_as = true` in a Rails
initializer. This is independent of whether we use the AR macros — the railtie
branches on the flag at boot, and the legacy branch is the one being removed.

Cheapest place: `engines/harness/lib/harness/engine.rb` (or a new
`engines/harness/config/initializers/ruby_llm.rb`). A new host initializer at
`config/initializers/ruby_llm.rb` also works. Either way the flag must be set
**before** the `ruby_llm.active_record` railtie initializer runs; `to_prepare` or
a plain `initializer` block both fire early enough.

Landed 2026-06-13 in `engines/harness/lib/harness/engine.rb` (8-line initializer
block, runs `before: "ruby_llm.active_record"`):

```ruby
initializer "harness.ruby_llm", before: "ruby_llm.active_record" do
  RubyLLM.configure { |c| c.use_new_acts_as = true }
end
```

**Optional, future work:**
- If we ever want to back the model registry with a DB table, add an AR model
  `Model` with `acts_as_model` and set `config.model_registry_class = "Model"`.
  Out of scope for the current review-tool product; we ship the gem's
  `models.json` and that's plenty.
- If a future workflow ever wants to persist a conversation turn-by-turn (vs the
  current "fire one ask, persist a `Harness::RunStep`" pattern), it would use the
  new `acts_as_chat` / `acts_as_message` / `acts_as_tool_call` macros on dedicated
  AR models. That is a product decision, not a migration.

## Follow-up (Part 2): engine test_helper path bug + broken Rakefile

While documenting the verification flow, discovered a pre-existing bug:
`engines/harness/test/test_helper.rb:2` used
`require_relative "../../config/environment"`, which from the file's directory
resolves to `engines/config/environment` (non-existent). The correct path is
`"../../../config/environment"` — one more `..` to land at the host's
`config/environment`. The engine's Rakefile was also broken: it set
`APP_RAKEFILE = File.expand_path("test/dummy/Rakefile", __dir__)` and tried to
`load "rails/tasks/engine.rake"`. There is no `test/dummy/Rakefile` and never
has been — the file aborted with `LoadError` on first invocation.

Both fixed 2026-06-13:

1. `engines/harness/test/test_helper.rb:2` — `"../../config/environment"` →
   `"../../../config/environment"`.
2. `engines/harness/Rakefile` — replaced the broken one with a minimal
   `Rake::TestTask` that scopes its pattern to the engine's test dir. No dummy
   app needed: the engine's test_helper loads the host's environment directly,
   so the engine shares the host's bundle.

### How to run engine tests

```bash
# from the host directory, using the host's bundle:
bundle exec rake -f engines/harness/Rakefile test
# → 27 runs, 76 assertions, 0 failures
```

Do not `cd engines/harness && bundle exec rake test` — that changes the bundle
context to the engine's gemspec, which doesn't include `bootsnap`, and the
host's `config/boot.rb` can't load. The `-f engines/harness/Rakefile`
invocation runs from the host's bundle.

## Verification (full suite)

- `bin/rails db:migrate` — completes cleanly, no deprecation line in output.
- `bin/rails runner "puts RubyLLM.config.use_new_acts_as"` — prints `true`.
- `bin/rails test` — 52 runs, 190 assertions, 0 failures, 0 errors, 0 skips
  (host tests).
- `bundle exec rake -f engines/harness/Rakefile test` — 27 runs, 76 assertions,
  0 failures, 0 errors, 0 skips (engine tests).
- Combined: 79 runs, 266 assertions, 0 failures. Matches the 2026-06-12
  close-out number.

## Sources

- Gem source: `ruby_llm-1.16.0/lib/ruby_llm/railtie.rb` (warning site)
- Gem source: `ruby_llm-1.16.0/lib/ruby_llm/configuration.rb:52`
  (`option :use_new_acts_as, false`)
- Gem source: `ruby_llm-1.16.0/lib/ruby_llm/active_record/acts_as.rb` (new API)
- Gem source: `ruby_llm-1.16.0/lib/ruby_llm/active_record/acts_as_legacy.rb`
  (legacy API)
- Gem source:
  `ruby_llm-1.16.0/lib/generators/ruby_llm/upgrade_to_v1_7/upgrade_to_v1_7_generator.rb`
  (codemod generator)
- Project: `Gemfile:39`, `Gemfile.lock:330`, `engines/harness/lib/harness/chat.rb`
- Project context: `.context/2026-06-12.ruby-llm-harness/`,
  `.context/2026-06-12.ruby-llm-harness/plan-ruby-llm-harness.md:64`
