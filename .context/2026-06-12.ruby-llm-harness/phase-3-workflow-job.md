---
status: completed
phase: 3
order: 3
plan: plan-manual-trigger-interface.md
phases_overview: plan-manual-trigger-interface-phases.md
difficulty: medium
model_hint: capable general model — workflow DSL, JSON-fence parsing, job retries
buck_hint: /b-build
ralph_complexity: multi
goal: "End-to-end job run: a Review row moves pending → running → succeeded with parsed JSON verdict, all without real network calls."
files:
  - engines/harness/app/prompts/review/code_review/v1.md.erb
  - config/initializers/workflows.rb
  - app/jobs/trigger_review_job.rb
  - test/jobs/trigger_review_job_test.rb
from_plan_steps: [5, 6]
depends_on: [2]
dependency_type: HARD
acceptance_criteria:
  - "[x] `engines/harness/app/prompts/review/code_review/v1.md.erb` exists; body instructs the model to respond with a single ```json ... ``` fence and nothing else; the documented JSON shape is `{ \"summary\": str, \"risk\": \"low|medium|high\", \"verdict\": \"approve|request_changes|comment\", \"concerns\": [ { \"file\": str, \"line\": int|null, \"message\": str } ] }`"
  - "[x] `config/initializers/workflows.rb` defines `Harness::Workflow.define :review_diff` with the two steps from the plan (`:summarize` uses `review.summary`; `:verdict` uses `review.code_review`, with `with:` lambda merging `summary:` from `:summarize`'s output); uses `model: \"openai/gpt-5.2\"` for both steps; runs in `Rails.application.config.after_initialize`"
  - "[x] `bin/rails runner \"Harness::Workflow.find(:review_diff).steps.map(&:name)\"` returns `[:summarize, :verdict]`"
  - "[x] `app/jobs/trigger_review_job.rb` extends `ApplicationJob`; `perform(review_id)` loads the Review, calls `mark_running!` (raises `Review::AlreadyTerminal` if so), fetches the PR + diff via `GithubClient`, asserts `head_sha` matches the stored one, calls `Harness::Workflow.find(:review_diff).run(input:)`; on success persists `harness_run_id`, `summary`, calls `mark_succeeded!`; on error sets `error_message`, calls `mark_failed!`, re-raises"
  - "[x] `retry_on Octokit::ServerError, wait: :polynomially_longer, attempts: 3` is declared on the job class"
  - "[x] JSON-fence parsing: `JSON.parse` on raw output first; if it starts with `\\`\\`\\`json` strip the fence and re-parse; fall back to storing the raw string in `summary` if neither parse succeeds"
  - "[x] `test/jobs/trigger_review_job_test.rb` covers: pending → running → succeeded with parsed JSON, missing fence (raw JSON still parses), fenced JSON (parses after strip), unparseable output (stores raw in summary, still succeeds), `Octokit::ServerError` is retried (assert `retry_on` registered), stale `head_sha` → failed, `Review::AlreadyTerminal` → re-raised, harness error → failed and re-raised"
  - "[x] `bin/rails test` exits 0 across host-app + engine"
  - "[x] No controller, view, route, auth, or layout file is touched in this phase"
completed_at: 2026-06-13
completed_by: buck-build
---

# Phase 3: Workflow + Job

## User Goal

A non-engineer can hit `/pull_requests`, see open PRs across all configured
repos, click "Review" on any of them, and read the harness's structured
verdict on a dedicated review page (with a deep link to `/harness/runs/:id`
for the full step-level ledger). Phases are slices of that single outcome.

## Context

Phase 1 brought up Octokit and `Repository`. Phase 2 added `Review` and
`GithubClient`. Phase 3 closes the data layer by giving the harness a
`review.code_review` prompt, defining the `:review_diff` workflow, and
shipping the `TriggerReviewJob` that orchestrates everything end-to-end.
After this phase, a `bin/rails runner` invocation of the job (or a
`perform_now` from a test) will move a `Review` row through
`pending → running → succeeded` and persist a parsed JSON verdict. Phase
4 then wraps that flow in a browser surface; Phase 5 proves it with an
integration test.

**User goal (inherited):** manual one-click review of real GitHub PRs.

## Implementation Details

Two of the plan's 13 steps land in this phase:

5. **Plan step 5 — Workflow definition + new prompt.**
   - New prompt at
     `engines/harness/app/prompts/review/code_review/v1.md.erb`. The
     body instructs the model to return a single ```json``` fence
     containing the documented shape. Concrete template:
     ```erb
     You are a code-review assistant. Read the diff and respond with a
     single JSON object — no prose, no commentary.

     ```json
     {
       "summary": "<one or two sentence summary of the change>",
       "risk": "low|medium|high",
       "verdict": "approve|request_changes|comment",
       "concerns": [
         { "file": "path/to/file.rb", "line": 42, "message": "..." }
       ]
     }
     ```

     PR: <%= @input[:title] %> (#<%= @input[:pr_number] %>)
     Repo: <%= @input[:repo] %>
     Base branch: <%= @input[:branch] %>
     <% if @input[:summary] -%>
     Prior summary: <%= @input[:summary] %>
     <% end -%>
     ```
     ```
     The exact final-fence closing backticks are part of the template;
     the `erb` block above is the body. The `with:` lambda in the
     workflow definition injects `:summary` into `ctx.input` for the
     `:verdict` step.
   - `config/initializers/workflows.rb`:
     ```ruby
     Rails.application.config.after_initialize do
       Harness::Workflow.define :review_diff do
         step :summarize,
              uses: "review.summary",
              model: "openai/gpt-5.2"

         step :verdict,
              uses: "review.code_review",
              model: "openai/gpt-5.2",
              with: ->(ctx) { ctx.input.merge(summary: ctx[:summarize].output) }
       end
     end
     ```
     - The harness's existing `Prompt::Loader` discovers the new
       `code_review/v1.md.erb` file at boot. No reload needed.
     - `Harness::Workflow.find(:review_diff)` returns a workflow with
       `steps: [:summarize, :verdict]`.

6. **Plan step 6 — TriggerReviewJob.**
   - `app/jobs/trigger_review_job.rb`:
     ```ruby
     class TriggerReviewJob < ApplicationJob
       queue_as :default

       retry_on Octokit::ServerError, wait: :polynomially_longer, attempts: 3

       def perform(review_id)
         review = Review.find(review_id)
         review.mark_running!
         repo = review.repository

         pr = GithubClient.new.pull_request(repo, review.pr_number)
         if pr.head_sha != review.head_sha
           raise "stale head_sha: stored=#{review.head_sha} live=#{pr.head_sha}"
         end

         diff = GithubClient.new.pull_request_diff(repo, review.pr_number)
         result = Harness::Workflow.find(:review_diff).run(
           input: {
             repo: repo.full_name,
             branch: pr.base_sha,
             pr_number: review.pr_number,
             title: review.pr_title,
             diff: diff
           }
         )

         verdict_step = result.steps.find { |s| s.name == :verdict }
         parsed = parse_verdict(verdict_step.output)

         review.update!(
           harness_run_id: result.run.id,
           summary: parsed["summary"] || verdict_step.output.to_s
         )
         review.mark_succeeded!
       rescue => e
         if review&.persisted? && !review.failed?
           review.mark_failed!(e)
         end
         raise
       end

       private

       def parse_verdict(raw)
         text = raw.to_s.strip
         text = text.sub(/\A```json\s*/i, "").sub(/```\s*\z/i, "").strip if text.start_with?("```")
         JSON.parse(text)
       rescue JSON::ParserError
         nil
       end
     end
     ```
     - `mark_running!` raises `Review::AlreadyTerminal` if the review
       is already in a terminal state. The job does not catch it —
       the global `rescue => e` catches the exception, marks the
       review failed, then re-raises so SolidQueue records the
       failure.
     - `review.update!` is used to set `harness_run_id` and `summary`
       in a single statement (so we can call `mark_succeeded!` after
       without overriding them).
     - The harness run id is read from `result.run.id` (the harness
       exposes this on the `Result` struct per the shipped engine).

7. **Tests — `test/jobs/trigger_review_job_test.rb`.** Cover:
   - **Happy path (raw JSON).** Stub `GithubClient` to return a PR
     with matching `head_sha` and a fixed diff. Stub
     `Harness::Workflow.find(:review_diff).run` to return a `Result`
     whose `steps` array contains `:summarize` (output: prose) and
     `:verdict` (output: a JSON string). Assert the review moves
     to `succeeded`, `harness_run_id` is set, `summary` matches the
     parsed JSON's `summary` field.
   - **Fenced JSON.** Output starts with ` ```json ` and ends with
     ` ``` `. Assert parsing still works.
   - **Unparseable output.** Output is gibberish. Assert `summary`
     is the raw string, status is still `succeeded` (the harness
     call didn't fail — we just couldn't parse).
   - **Stale head_sha.** `GithubClient` returns a PR with a
     different `head_sha`. Assert review is `failed` with an error
     message mentioning "stale", and the original error is
     re-raised.
   - **Harness raises.** Stub `Harness::Workflow.find` to raise.
     Assert review is `failed` and error is re-raised.
   - **Octokit::ServerError retried.** Use ActiveJob's `assert_enqueued_jobs`
     or `perform_enqueued_jobs` with a test adapter that counts
     retry attempts. Simpler: assert the class declares
     `retry_on Octokit::ServerError, attempts: 3` by introspecting
     `TriggerReviewJob.rescue_handlers` (or by triggering the
     handler and counting the reschedule). Use the
     `ActiveJob::TestHelper` from the harness's existing tests.
   - **Already-terminal review.** Insert a `Review` with
     `status: "succeeded"`, perform the job, assert
     `Review::AlreadyTerminal` propagates and `mark_failed!` was
     NOT called (the global rescue only catches if not already
     failed — re-raise path: a review that was succeeded, then
     marked failed, then re-raised; but the plan wants the
     terminal guard to raise, not silently no-op).

## Risks

- **JSON fence stripping regex.** Three backticks are easy to
  mistype; the LLM may also produce ` ```JSON` (uppercase),
  trailing whitespace, or a final fence with no newline. The
  `parse_verdict` regex is permissive (`/\A```json\s*/i`,
  `/```\s*\z/i`); if it still fails, the raw text is stored. This
  is the plan's documented fallback — do not add a third regex
  pass.
- **Harness's `result.run.id` shape.** The shipped harness exposes
  `result.run` (a `Harness::Run` AR record) with `.id`. If the
  harness has changed (it shouldn't — `09984c1` is the locked
  commit), Phase 3 will fail at job test time. Read
  `engines/harness/app/services/harness/workflow/runner.rb` to
  confirm the Result struct before writing the test.
- **Workflow definition timing.** The `after_initialize` block
  means the workflow is registered when Rails boots. In tests,
  Rails boots for every test class. Confirm
  `Harness::Workflow.find(:review_diff)` works in a test before
  writing the job test.
- **SolidQueue retry semantics.** `retry_on` with
  `wait: :polynomially_longer` and `attempts: 3` is the standard
  ActiveJob pattern. In tests, the `:test` adapter doesn't
  reschedule — use `perform_enqueued_jobs` to chain retries, or
  assert by reading `rescue_handlers`.
- **Cross-engine migration order.** Phase 3 does not run new
  migrations. The harness tables from `plan-ruby-llm-harness.md`
  are already in `db/schema.rb`. The `reviews.harness_run_id`
  integer column accepts any value, including nil — so the job
  test can assert `harness_run_id: <id>` where `<id>` is the
  return value of the stubbed harness result.
- **`Harness::Chat` is the integration boundary.** If the harness's
  Chat wrapper is the path that talks to the LLM, the job's stub
  for `Harness::Workflow.find(...).run` short-circuits it entirely
  in tests. The integration test in Phase 5 still exercises the
  real harness (with a stubbed `RubyLLM.chat`) for the full flow.

## Verification

```bash
# 1. New prompt file is discovered
bin/rails runner 'puts Harness::Prompt::Loader.registry.keys.grep(/review/).sort.inspect'
# expect: ["review/code_review", "review/summary"]

# 2. Workflow is defined
bin/rails runner 'puts Harness::Workflow.find(:review_diff).steps.map(&:name).inspect'
# expect: [:summarize, :verdict]

# 3. Job tests pass
bin/rails test test/jobs/trigger_review_job_test.rb

# 4. Review model tests still pass
bin/rails test test/models/review_test.rb

# 5. Full suite still green
bin/rails test
```

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
