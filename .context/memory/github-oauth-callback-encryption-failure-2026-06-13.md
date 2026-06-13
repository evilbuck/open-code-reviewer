---
date: 2026-06-13
domains:
  - auth
  - encryption
  - callbacks
topics:
  - github-oauth
  - active-record-encryption
  - redirect-handler
  - callbacks-controller
related:
  - .context/2026-06-13.github-oauth-connect/research-oauth-callback-encryption-failure.md
  - .context/2026-06-13.github-oauth-connect/plan-github-oauth-connect-phases.md
  - .context/2026-06-13.github-oauth-connect/phase-1-user-foundation.md
  - .context/2026-06-13.github-oauth-connect/research-oauth-click-diagnosis.md
  - app/models/user.rb
  - app/controllers/auth/callbacks_controller.rb
priority: high
status: completed
subject: 2026-06-13.github-oauth-connect
artifacts:
  - .context/2026-06-13.github-oauth-connect/research-oauth-callback-encryption-failure.md
---

## Summary

Diagnosed the OAuth redirect handler crash after successful GitHub consent.

Error: `ActiveRecord::Encryption::Errors::Configuration: Missing Active Record encryption credential: active_record_encryption.primary_key`

Fires on `user.save!` inside `Auth::CallbacksController#github` when it first assigns a real `github_access_token` from the live OAuth response.

## Root cause

Development boot has zero Active Record encryption configuration:

- `config/environments/development.rb`: nothing under `active_record.encryption.*`
- No initializer loads `tmp/development_encryption_keys.yml`
- `bin/rails db:encryption:init` prints keys and instructs to put them under `active_record_encryption:` in `config/credentials.yml.enc` (it does not write the tmp file the plan expected)

The `User` model (Phase 1) deliberately bypasses the `encrypts` macro and directly calls `ActiveRecord::Encryption.encryptor.encrypt(..., key_provider: ActiveRecord::Encryption.key_provider)`. The key_provider getter raises `Configuration` on first access if `primary_key` (and friends) are unset.

Test env works because `config/environments/test.rb` hardcodes the three values at boot. The OAuth integration test uses `test_mode` and never exercises a real dev callback path.

The plan (phase-1 + phasing doc) stated "Rails 8 auto-generates ... writes them to tmp/<env>_encryption_keys.yml ... no credentials setup". That assumption was not implemented in any environment config or boot code. The defect was latent until the first real token write in the redirect handler.

## Impact on redirect handler

The handler (`callbacks_controller.rb:25`) is the only production-like path that:
- receives a live `auth["credentials"]["token"]`
- assigns it via the model's writer (queues the pending plaintext)
- calls `save!` (triggers the before_save encryptor)

All prior surfaces (layout button, request phase, model tests, mocked test-mode callback) never executed that combination against a plain development Rails process.

## Next

Provide the three keys (`primary_key`, `deterministic_key`, `key_derivation_salt`) to the development environment before the redirect handler can complete the User upsert and issue the final redirect to repositories.
