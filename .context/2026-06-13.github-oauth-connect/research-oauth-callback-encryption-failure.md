---
status: completed
date: 2026-06-13
subject: 2026-06-13.github-oauth-connect
topics:
  - github-oauth
  - omniauth
  - active-record-encryption
  - callbacks
  - redirect-handler
related:
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-1-user-foundation.md
  - .context/2026-06-13.github-oauth-connect/research-oauth-click-diagnosis.md
informs:
  - phase-2-omniauth-wiring
---

# OAuth redirect handler diagnosis: encryption configuration error on callback

## Symptom

After the Turbo fix allowed the browser to reach GitHub and return, the OAuth callback (`/auth/github/callback`) crashes with:

```
ActiveRecord::Encryption::Errors::Configuration (Missing Active Record encryption credential: active_record_encryption.primary_key)
```

Stack:
- `app/models/user.rb:71` → `encrypt_value`
- `app/models/user.rb:49` → `encrypt_github_access_token_attr`
- `app/controllers/auth/callbacks_controller.rb:25` → `user.save!`

The page never reaches the "Connected as @..." flash + redirect to `/repositories`.

## Exact failure point (the redirect handler)

`Auth::CallbacksController#github` (lines 15-25):

```ruby
user = User.find_or_initialize_by(github_id: auth["uid"])
... populate fields ...
user.github_access_token = auth.dig("credentials", "token")   # queues pending value
user.github_scope        = ...
user.connected_at = Time.current
user.save!   # <-- triggers before_save encryptors
```

The assignment to `github_access_token=` only stores in `@pending_github_access_token`. The `before_save :encrypt_github_access_token_attr` (conditional on `should_encrypt_access_token?`) runs on `save!` and calls `encrypt_value`, which does:

```ruby
ActiveRecord::Encryption.encryptor.encrypt(
  plaintext,
  key_provider: ActiveRecord::Encryption.key_provider,  # lazy
  ...
)
```

`ActiveRecord::Encryption.key_provider` (via `Context#key_provider` → `build_default_key_provider`) calls into `ActiveRecord::Encryption.config.primary_key`, whose getter is:

```ruby
def primary_key
  public_send("has_#{key}?") or
    raise Errors::Configuration, "Missing Active Record encryption credential: active_record_encryption.#{key}"
end
```

No key → immediate Configuration error before any encryption actually occurs.

## Why the error only appears on the live OAuth redirect path

- **Test environment**: `config/environments/test.rb` hardcodes the three values at boot:
  ```ruby
  config.active_record.encryption.primary_key = "test_..."
  config.active_record.encryption.deterministic_key = "test_..."
  config.active_record.encryption.key_derivation_salt = "test_..."
  ```
  All 85+ tests (including `github_oauth_flow_test.rb` which exercises the callback under `test_mode`) pass because encryption is satisfied.

- **Development environment**: `config/environments/development.rb` contains **zero** `active_record.encryption.*` settings. `config/application.rb` only does `load_defaults 8.1`.

- Prior manual probes (`bin/rails runner` creating Users) and the sign-in form work were either:
  - not hitting a real token write, or
  - using the test environment (rake test), or
  - hitting the error in ways that were masked (e.g., earlier large numbers of `runner` probes that didn't assign tokens).

The first time a **real browser OAuth round-trip** writes a real `github_access_token` value and calls `save!` is inside the redirect handler after GitHub's consent page.

## Plan vs. reality (the broken assumption)

From `phase-1-user-foundation.md` and `plan-github-oauth-connect-phases.md` (Phase 1 risk closure):

> "Rails 8 auto-generates AR encryption keys. ... On first encryption use in dev/test, Rails generates keys and writes them to `tmp/<env>_encryption_keys.yml` with a warning. ... No credentials setup."

Reality in this Rails 8.1.3 checkout:
- `bin/rails db:encryption:init` prints the keys and tells the operator to **add them to credentials** (`config/credentials.yml.enc` under `active_record_encryption:`). It does **not** write a `tmp/development_encryption_keys.yml`.
- There is no initializer, railtie hook, or `development.rb` stanza that loads any `tmp/*_encryption_keys.yml` file.
- `ActiveRecord::Encryption::Config` raises on first access to an unset `primary_key`/`deterministic_key`/`key_derivation_salt`; it does not fall back to auto-generation at runtime for the app process.
- The `User` model deliberately avoids the `encrypts` macro (workaround for Rails 8.1.3 alias registration) and directly invokes the encryptor with an explicit `key_provider: ActiveRecord::Encryption.key_provider`. This makes the missing config fatal at the exact moment of first token persistence.

Result: the "no setup" story in the plan was not implemented in the environment configuration or boot sequence. The encryption requirement was invisible until the first production-like write in the OAuth callback.

## Why the redirect handler specifically

The redirect handler is the only code path that:
1. Receives a real `omniauth.auth` hash with a live `credentials.token` from GitHub.
2. Assigns it to the User model attribute that triggers the pending-encryption before_save.
3. Calls `save!` (not just build/validate).

All earlier surfaces (layout, request phase, test mocks, model unit tests under test env) never executed that combination in a development boot.

## Scope of the defect

- Not in `safe_omniauth_origin` (the open-redirect guard) — that code is never reached.
- Not in the OmniAuth strategy or routes.
- Not a token leakage or decryption issue.
- Purely missing runtime configuration for Active Record encryption in the development environment, exposed by the first real token-persisting write in the OAuth callback controller.

## Next required action (for completeness)

Provide the three encryption values to development (either by wiring `db:encryption:init` output into credentials + reading them in an initializer or `development.rb`, or by mirroring the test.rb pattern with dev-specific values, or by implementing the tmp-file load that the plan assumed). The redirect handler will then be able to complete the User upsert and issue the final redirect.

This is the blocker that prevents "click sign in → GitHub consent → return → signed in" from working end-to-end in a browser against a dev server.
