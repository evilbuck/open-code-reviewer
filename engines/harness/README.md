# Harness

A Rails-mountable engine that wraps [Ruby LLM](https://rubyllm.com/) and gives
a small team a single, governed surface to define, version, override, and
execute LLM prompts and workflows across multiple providers.

## Status

`0.1.0` — MVP. Linear workflows, code + DB hybrid prompt storage, run ledger,
minimal Hotwire admin. Tool calling, DAG execution, and richer admin
features are deferred to phase 2.

## Adding a prompt (code-first)

1. Create a file at `engines/harness/app/prompts/<category>/<slug>/v<n>.md.erb`.
   The path becomes the prompt slug (`<category>.<slug>`).
2. Use `<%= ... %>` for dynamic interpolation from the run's `input` hash.
3. The next boot auto-discovers the prompt via `Harness::Prompt::Loader`.

Example (`app/prompts/review/summary/v1.md.erb`):

```erb
You are reviewing a code change.

Repository: <%= input[:repo] %>
Diff:
```
<%= input[:diff] %>
```

Produce a one-paragraph summary of the intent and risk.
```

## Overriding a prompt in production

In `bin/rails console`:

```ruby
Harness::PromptVersion.create!(
  slug: "review.summary",
  version: 99,
  body: "Summarize this diff in one sentence.",
  format: "text",
  expires_at: 30.days.from_now,
  notes: "hotfix for v0.4 release"
)
```

The `Resolver` checks the DB first; the code version remains the default.

## Adding a workflow

```ruby
# app/workflows/review_diff.rb (loaded by the host app)
Harness::Workflow.define :review_diff do
  step :gather,
       uses: "review.summary",
       model: "openai/gpt-5.2"

  step :critique,
       uses: "review.critique",
       with: ->(ctx) { { diff: ctx.input[:diff], summary: ctx[:gather].output } },
       model: "xai/grok-3"
end
```

Each step runs sequentially in MVP; the predecessor step's output is
available in the next step's `with:` lambda via `ctx[:<step_name>].output`.

## Running a workflow

```ruby
result = Harness::Workflow.find(:review_diff).run(input: { repo: "opencode-reviewer", diff: "..." })
result.steps.each { |s| puts "#{s.name}: #{s.output}" }
```

Every invocation is persisted in `harness_runs` + `harness_run_steps` with
tokens, cost, latency, and the resolved prompt version.

## Tests

```bash
cd engines/harness && bundle exec rake test
```

## Configuration

Provider API keys are read from ENV (or from `Rails.application.credentials.llm`
when the host's `Credentials::RailsCredentials` adapter is wired — see
`docs/agents/llm-credential-adapter.md`). Custom base URLs for compatible
providers are also read.

| Provider        | Key ENV                  | Base URL ENV / default                                 | Adapter       |
|-----------------|--------------------------|---------------------------------------------------------|---------------|
| openai          | `OPENAI_API_KEY`         | (default OpenAI)                                        | OpenAI        |
| xai             | `XAI_API_KEY`            | `XAI_API_BASE`                                          | OpenAI-compat |
| minimax         | `MINIMAX_API_KEY`        | `MINIMAX_API_BASE` (default `https://api.minimax.io/anthropic`)  | Anthropic-compat |
| openrouter      | `OPENROUTER_API_KEY`     | (default OpenRouter)                                   | OpenRouter    |
| zai-coding-plan | `ZAI_API_KEY`            | `ZAI_API_BASE`                                          | OpenAI-compat |

### minimax (Anthropic-compatible)

MiniMax exposes an Anthropic-shaped API
([docs](https://platform.minimax.io/docs/api-reference/text-anthropic-api)).
The harness ships a tiny provider class —
`Harness::Providers::Minimax` — that subclasses `RubyLLM::Providers::Anthropic`
and overrides `api_base` + `headers` to point at MiniMax. It is registered
with RubyLLM at boot (`Harness::Engine`'s `harness.minimax_provider`
initializer) so workflows can address it directly:

```ruby
Harness::Workflow.define :review_diff do
  step :summarize, uses: "review.summary", model: "minimax/MiniMax-Text-01"
end
```
## Future

- Tool / function calling registry (phase 2)
- DAG / parallel step execution (phase 2 — data model already records
  predecessor ids)
- Run replay, prompt version diff, A/B traffic split (phase 1.5)
- Extraction to a standalone gem (when the shape stabilizes)
