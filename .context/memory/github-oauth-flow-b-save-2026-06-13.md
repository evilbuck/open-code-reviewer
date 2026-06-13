---
date: 2026-06-13
domains:
  - auth
  - encryption
  - testing
topics:
  - github-oauth
  - omniauth
  - turbo
  - active-record-encryption
  - redirect-handler
  - b-save
related:
  - .context/2026-06-13.github-oauth-connect/research-oauth-click-diagnosis.md
  - .context/2026-06-13.github-oauth-connect/research-oauth-callback-encryption-failure.md
  - .context/2026-06-13.github-oauth-connect/phase-2-omniauth-wiring.md
  - .context/backlog/items/github-oauth-phase-2-omniauth-wiring.md
  - .context/2026-06-13.github-oauth-connect/index.md
priority: high
status: completed
subject: 2026-06-13.github-oauth-connect
artifacts:
  - app/views/layouts/application.html.erb
  - config/environments/development.rb
  - config/initializers/omniauth.rb (reverted diagnostics)
  - .context/memory/github-oauth-callback-encryption-fixed-2026-06-13.md
---

## b-save: GitHub OAuth sign-in + callback now functional end-to-end in development

### Work completed in this Buck unit
- Turbo form submission bug (sign-in button did nothing visible).
- Active Record encryption Configuration error on first real token write in the redirect handler.

### Changes that made the flow work
1. `app/views/layouts/application.html.erb`
   - Added `form: { data: { turbo: false } }` to the "Sign in with GitHub" `button_to`.
   - Reason: Turbo was doing a `fetch` for the POST to `/auth/github`; the 302 to GitHub's OAuth authorize endpoint was blocked by CORS inside the fetch. Full-page navigation is required for the OAuth request phase.

2. `config/environments/development.rb`
   - Added the three AR encryption values produced by the operator's `bin/rails db:encryption:init`:
     ```ruby
     config.active_record.encryption.primary_key = "PAkW7LU7zdmk9TpldQKpbl6Wn092rJsb"
     config.active_record.encryption.deterministic_key = "akJubon2yoDPBPVSr3Ix2bbOp9dN8G61"
     config.active_record.encryption.key_derivation_salt = "AZeT7K335WgQ37ZChyKYQAQ4QoEUgOjS"
     ```
   - These satisfy `ActiveRecord::Encryption.key_provider` when `User#encrypt_value` (called from the `before_save` encryptor) runs on `user.save!` inside `Auth::CallbacksController#github`.

3. Temporary diagnostics in `config/initializers/omniauth.rb` were removed (setup lambda + on_failure hook).

### Confirmation (user report + prior reproduction)
- "needed a server restart" — after restart the dev server picked up the encryption config.
- The full browser flow now succeeds:
  - Click "Sign in with GitHub" → navigates to GitHub login/consent.
  - Return to `/auth/github/callback` → `CallbacksController#github` does the upsert + `user.save!` (encrypts the live `github_access_token`).
  - Sets `session[:user_id]`.
  - Issues flash notice + redirect to `repositories_path` (or safe `omniauth.origin`).
- No more "nothing happens" and no more `Missing Active Record encryption credential` crash.

### Test status
- Targeted: 15 runs (OAuth integration + repositories controller + user encryption tests), 47 assertions, 0 failures.
- Full suite: 85 runs, 301 assertions, 0 failures, 0 errors.

### Durable state updates performed
- Backlog item `github-oauth-phase-2-omniauth-wiring.md` marked `status: completed`, `completed: 2026-06-13`.
- Phase 2 doc frontmatter + added `resolution_note`.
- Subject `index.md` phase table updated (Phase 1 + Phase 2 = completed).
- Memory index updated with this b-save entry.
- This file + prior research/memory files provide the audit trail.

### Next (per phasing)
Phase 3 (Connect flow) can now be started: the signed-in user with a real encrypted token is available for `Repositories::ConnectsController` to call Octokit on behalf of `current_user`.

This b-save closes the "make OAuth sign-in actually work from the browser in dev" milestone for the GitHub OAuth connect effort.
