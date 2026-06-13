# Next step: connect the harness to a real consumer

The Ruby LLM Harness (`engines/harness/`) is built and committed
(`09984c1`). 27 tests pass. The host app (`opencode-reviewer`) is **empty**
— no models, controllers, or workflows defined. The harness is the
substrate; the first workflow that uses it is what makes it valuable.

## Goal

Run a real LLM-backed review of a code diff, end-to-end, with a real API
key, viewed in `/harness/runs`.

## Current state

- `engines/harness/` is built, mounted at `/harness`.
- `Harness.config.providers` loads 5 providers (openai, xai, minimax,
  openrouter, zai-coding-plan) from ENV.
- The example prompt at
  `engines/harness/app/prompts/review/summary/v1.md.erb` is a placeholder
  — replace it with a real review prompt.
- No provider keys are configured. `bin/rails runner` works for non-LLM
  paths (Resolver, Pricer, DSL) but `Harness::Chat#call` will hit a
  missing-key error.
- No `Diff` model, no review controller, no `Harness::Step::Ruby` for
  non-LLM steps.

## Plan (smallest viable)

### 1. Add OpenAI key (5 min)

```bash
bin/rails credentials:edit
# add:
# openai_api_key: sk-...
```

`config/initializers/harness.rb` (new file):

```ruby
Rails.application.config.to_prepare do
  ENV["OPENAI_API_KEY"] ||= Rails.application.credentials.dig(:openai_api_key)
end
```

Verify: `bin/rails runner "puts Harness.config.provider(:openai)[:api_key][0, 6]"` should print `"sk-..."` (or first 4 chars).

### 2. Replace the placeholder prompt (15 min)

`engines/harness/app/prompts/review/summary/v1.md.erb` — write a real
review-style prompt (e.g. "Given a diff, return a JSON object with
`summary`, `risk`, `verdict`"). Use `<%= input[:repo] %>` / `<%= input[:diff] %>`
for interpolation. The harness renders this body via ERB before sending to
the LLM.

### 3. Define the first workflow (5 min)

`config/initializers/workflows.rb` (new file):

```ruby
Rails.application.config.after_initialize do
  Harness::Workflow.define :review_diff do
    step :summarize, uses: "review.summary", model: "openai/gpt-5.2"
    step :critique,  uses: "review.summary", model: "openai/gpt-5.2",
                      with: ->(ctx) {
                        { repo: ctx[:input][:repo],
                          diff: ctx[:input][:diff],
                          summary: ctx[:summarize].output }
                      }
  end
end
```

### 4. Trigger from `bin/rails runner` (2 min)

```ruby
result = Harness::Workflow.find(:review_diff).run(
  input: { repo: "opencode-reviewer", diff: "+ puts 'hello world'" }
)
result.steps.each { |s| puts "#{s.name}: #{s.output.to_s[0, 200]}" }
```

Verify: 1 Run + 2 RunSteps created, both with real token counts + cost from
the OpenAI response.

### 5. View in admin (2 min)

```bash
bin/rails server
# open http://localhost:3000/harness/runs
# click the run; see inputs, outputs, token counts, cost, latency
```

### 6. Override the prompt without a deploy (3 min)

In `bin/rails console`:

```ruby
Harness::PromptVersion.create!(
  slug: "review.summary", version: 99, format: "text",
  body: "Hotfix: respond with one sentence only."
)
```

Re-run the workflow. The Resolver now returns `v99` from the DB instead
of `v1` from code. Verify the override is recorded in
`harness_prompt_versions`.

## Done when

- [ ] `bin/rails runner` step 4 returns 2 steps with non-empty output
- [ ] `/harness/runs` shows the new run with real token counts and cost
- [ ] Creating a `Harness::PromptVersion` for `review.summary` makes the
      next run use the override (visible in `RunStep.prompt_version`)

## After that — the bigger work

These are NOT in the harness MVP. Build them next, in order:

1. **`Diff` model** in `app/models/diff.rb` — host-app domain object the
   workflow consumes. The harness's job ends at "give the LLM a string
   and capture the response." The host owns the diff-fetching.
2. **`Harness::Step::Ruby`** — non-LLM step type. Lets a workflow do
   `step :gather_diff, ruby: ->(ctx) { Diff.from_pr(...) }` between LLM
   steps. Needs a small addition to the Runner.
3. **`ReviewsController`** — `POST /reviews` to enqueue a workflow run via
   Solid Queue, `GET /reviews/:id` to show the result. The harness's
   JSON API at `/harness/runs/:id` is the run ledger; the host's
   controller is the product surface.
4. **GitHub PR webhook** — wire `ReviewsController#create` to a
   `pull_request` webhook handler. The actual consumer use case.
5. **Provider expansion** — add real base URLs for minimax + zai in
   production credentials, add their pricing rows to
   `engines/harness/config/pricing.yml`.

## Useful references

- Plan: `.context/2026-06-12.ruby-llm-harness/plan-ruby-llm-harness.md`
- Review (Pass): `.context/2026-06-12.ruby-llm-harness/review-ruby-llm-harness.md`
- Memory: `.context/memory/ruby-llm-harness-mvp-2026-06-12.md`
- Engine README: `engines/harness/README.md`
- Commit: `09984c1`
