## Title

fix(harness): correct :minimax default base URL and pricing key

## Body

`TriggerReviewJob` was failing with OpenAI API key errors because
`Harness::Workflow.define :review_diff` pointed at a `model:` string the
provider registry could not resolve. Three coupled bugs:

1. `config/initializers/workflows.rb` was set to a non-existent
   `minimax/MiniMax-M2.7-highspeed` style key — no such provider was
   registered. Switched both steps to `minimax/MiniMax-M3`, which is
   supported on the existing `:minimax` (Anthropic-compat) provider.
2. `engines/harness/config/pricing.yml` had no row for
   `minimax/MiniMax-M3`, so `Harness::Pricer#rates_for` would raise
   `UnknownModel` for any successful run. Renamed the stale
   `minimax-coding-plan/MiniMax-M3` row to `minimax/MiniMax-M3` (same
   rates: 1.00 prompt / 4.00 completion).
3. `Harness::Providers::Minimax::DEFAULT_API_BASE` was
   `https://api.minimax.io` — the wrong endpoint. MiniMax's
   Anthropic-compatible API lives at
   `https://api.minimax.io/anthropic`
   (https://platform.minimax.io/docs/api-reference/text-anthropic-api).
   Corrected the constant and the README providers table to match.

The user's `llm.minimax_api_key` credential is the key the existing
`:minimax` provider class reads; no new provider needed. Setting
`llm.minimax_api_base` in credentials is now optional since the
default matches the documented public endpoint.

Regression coverage:
- `pricer_test.rb` pins `rates_for("minimax/MiniMax-M3")`
- `minimax_provider_test.rb` pins the default api_base
- `bin/rails test` — 95 runs, 318 assertions, 0 failures, 0 errors

Files:
- config/initializers/workflows.rb
- engines/harness/config/pricing.yml
- engines/harness/lib/harness/providers/minimax.rb
- engines/harness/test/services/harness/pricer_test.rb
- engines/harness/test/services/harness/providers/minimax_provider_test.rb
- engines/harness/README.md
- docs/agents/llm-credential-adapter.md
