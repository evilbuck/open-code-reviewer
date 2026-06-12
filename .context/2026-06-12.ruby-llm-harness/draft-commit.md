## Title

feat(harness): rails-mountable engine for prompt + workflow management

## Body

Implements the Ruby LLM Harness MVP per `.context/2026-06-12.ruby-llm-harness/plan-ruby-llm-harness.md`.

- New `engines/harness/` Rails-mountable engine wrapping Ruby LLM 1.16
- Driver layer: 5 providers (openai, xai, minimax, openrouter, zai-coding-plan) via Harness::Config
- Prompt registry: code-first at `app/prompts/<category>/<slug>/v<n>.{md,md.erb,yml}` with DB override (harness_prompt_versions) — DB wins when present and unexpired
- Workflow engine: class-level DSL + sequential Runner; records predecessor_ids per step for phase 2 DAG support
- Run ledger: harness_runs + harness_run_steps with token counts (input/output), cost (vendored pricing YAML), latency, output, errors
- JSON API + minimal Hotwire admin at /harness (HTTP Basic Auth in production, bypass in dev/test)
- 27 tests, 76 assertions, 0 failures
- Extraction-seam test ensures no host-app references in the engine

DAG execution, tool calling, run replay, prompt diffing, and standalone gem publication are deferred to phase 2 / 1.5.

Refs: .context/2026-06-12.ruby-llm-harness/{brainstorm,plan,review}-ruby-llm-harness.md
