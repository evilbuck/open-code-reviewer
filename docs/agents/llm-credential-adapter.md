# LLM Credential Adapter

## What & why

Review jobs (`TriggerReviewJob`) run harness workflows that call `RubyLLM.chat`.
RubyLLM reads provider API keys from its `Configuration`. Keys were never wired,
so every chat call failed with an OpenAI API key error.

The fix is an **adapter pattern** with a deliberate ownership boundary:

- **Harness engine** (open source) — defines the swappable contract only.
- **Host app** (proprietary) — owns the adapter implementations: today Rails
  credentials, later a multi-tenant encrypted DB.

```
config/credentials.yml.enc          app/credentials/              engines/harness/lib/harness/config.rb
  llm:                                credentials/                   ┌─────────────────────────────┐
    openai_api_key: sk-...      ┌──►   base.rb   (Credentials::Base) │ Harness::Config             │
                                 │     rails_credentials.rb          │   credentials_provider  ◄────┘
config/initializers/harness.rb ──┘     (Credentials::RailsCredentials)
  # wires adapter + configure_ruby_llm!
                                              │
                                              ▼
                                      Harness::Config#configure_ruby_llm!
                                              │
                                              ▼
                                      RubyLLM.configure { |c| c.openai_api_key = ... }
```

## Contract

Any object answering these two methods is a valid adapter (duck-typed; the
engine never type-checks):

```ruby
api_key(provider_id)  -> String | nil   # e.g. :openai, :minimax, :"zai-coding-plan"
api_base(provider_id) -> String | nil   # optional; for OpenAI-compatible providers
```

`Credentials::Base` raises `NotImplementedError` to document the seam.

## Adding a new key source (future multi-tenant DB)

1. Subclass `Credentials::Base` under `app/credentials/` (host app only):

   ```ruby
   class Credentials::TenantDb < Credentials::Base
     def initialize(tenant:)
       @tenant = tenant
     end

     def api_key(provider_id)
       EncryptedCredential.find_by(tenant: @tenant, provider: provider_id)&.value
     end

     def api_base(provider_id) = nil
   end
   ```

2. Swap it in `config/initializers/harness.rb`:

   ```ruby
   Harness.config.credentials_provider = Credentials::TenantDb.new(tenant: Current.tenant)
   Harness.config.configure_ruby_llm!
   ```

No engine change required. The engine ships without any knowledge of the key
source.

## Provider → credential mapping

Provider ids mirror the engine's `Harness::Config::PROVIDER_KEYS` env names,
lowercased to credential keys:

| Provider          | `api_key` credential             | `api_base` credential (optional) |
|-------------------|----------------------------------|----------------------------------|
| `:openai`         | `llm.openai_api_key`             | `llm.openai_api_base`            |
| `:minimax`        | `llm.minimax_api_key`            | `llm.minimax_api_base`           |
| `:openrouter`     | `llm.openrouter_api_key`         | —                                |
| `:xai`            | `llm.xai_api_key`                | `llm.xai_api_base`               |
| `:"zai-coding-plan"` | `llm.zai_api_key`             | `llm.zai_api_base`               |

## Files

- `engines/harness/lib/harness/config.rb` — swappable `credentials_provider`,
  `configure_ruby_llm!`, built-in `EnvCredentials` + `NullCredentials`.
- `app/credentials/credentials/base.rb` — abstract contract.
- `app/credentials/credentials/rails_credentials.rb` — reads `credentials.llm.*`.
- `config/initializers/harness.rb` — boot wiring.
- Tests: `engines/harness/test/services/harness/config_test.rb`,
  `test/credentials/credentials_adapter_test.rb`,
  `test/integration/harness_credential_wiring_test.rb`.

## `:minimax` provider

The `:minimax` provider is the Anthropic-compatible adapter
(`Harness::Providers::Minimax`, registered by `Harness::Engine` at boot).
MiniMax exposes the API at `https://api.minimax.io/anthropic`
([docs](https://platform.minimax.io/docs/api-reference/text-anthropic-api));
that is also the `Harness::Providers::Minimax#DEFAULT_API_BASE` so no
`llm.minimax_api_base` override is required.

Supported model ids on the Anthropic-compat endpoint: `MiniMax-M3`,
`MiniMax-M2.7`, `MiniMax-M2.7-highspeed`, `MiniMax-M2.5`,
`MiniMax-M2.5-highspeed`, `MiniMax-M2.1`, `MiniMax-M2.1-highspeed`, `MiniMax-M2`.
Address them as `minimax/<model>` in workflow `model:` strings (e.g.
`model: "minimax/MiniMax-M3"`).

## Debugging

```ruby
Harness.config.credentials_provider.class        # => Credentials::RailsCredentials
Harness.config.providers[:openai][:api_key]      # => "sk-proj-..." (or nil)
RubyLLM.config.openai_api_key.to_s[0, 12]        # => "sk-proj-..."
```

If `RubyLLM.config.openai_api_key` is empty, the adapter or the initializer
wiring is the problem — not the review job.
