---
status: pending
phase: 1
order: 1
plan: plan-github-oauth-connect.md
phases_overview: plan-github-oauth-connect-phases.md
difficulty: medium
model_hint: capable general model — AR encryption setup, partial-unique index migration, model authoring, concern design
buck_hint: /b-build
ralph_complexity: single
goal: "A `User` model exists with encrypted token storage; `repositories.user_id` is a nullable FK with partial unique indexes; `current_user` resolves from `session[:user_id]` and is exposed in `ApplicationController`; a basic `SessionsController#destroy` clears the session. No UI yet, no OmniAuth yet."
files:
  - db/migrate/20260613000003_create_users.rb
  - db/migrate/20260613000004_add_user_to_repositories.rb
  - app/models/user.rb
  - app/models/repository.rb
  - app/controllers/concerns/current_user.rb
  - app/controllers/application_controller.rb
  - app/controllers/sessions_controller.rb
  - test/fixtures/users.yml
  - test/models/user_test.rb
  - test/models/repository_test.rb
  - test/controllers/sessions_controller_test.rb
from_plan_steps: [1, 2 (partial), 4 (partial), 16 (partial — User model + session foundation only)]
depends_on: []
dependency_type: NONE
acceptance_criteria:
  - "[ ] `db/migrate/20260613000003_create_users.rb` exists; `bin/rails db:migrate` creates `users` with `github_id:bigint NOT NULL`, `github_login:string NOT NULL`, `name:string`, `email:string`, `avatar_url:string`, `encrypted_github_access_token:string` (Rails encrypts column), `encrypted_github_scope:string`, `connected_at:datetime`, `created_at`, `updated_at`; unique index on `github_id`"
  - "[ ] `db/migrate/20260613000004_add_user_to_repositories.rb` exists; runs `add_reference :repositories, :user, foreign_key: true, null: true` then `remove_index :repositories, name: 'index_repositories_on_owner_and_name'` then adds two partial unique indexes: one on `[:owner, :name]` with `where: 'user_id IS NULL'` (named `index_repositories_on_owner_name_orphan`), one on `[:user_id, :owner, :name]` with `where: 'user_id IS NOT NULL'` (named `index_repositories_on_user_id_owner_name`); the `down` reverses this"
  - "[ ] `bin/rails db:migrate` runs both migrations cleanly; `db/schema.rb` reflects new columns + indexes; `bin/rails db:rollback STEP=2` reverses cleanly"
  - "[ ] `app/models/user.rb` defines `has_many :repositories, dependent: :nullify`, `encrypts :github_access_token`, `encrypts :github_scope`, `validates :github_id, presence: true, uniqueness: true`, `validates :github_login, presence: true`, and a `display_name` helper returning `name.presence || \"@#{github_login}\"`"
  - "[ ] `app/models/repository.rb` adds `belongs_to :user, optional: true`; adds `scope :for_user, ->(u) { u ? where(user_id: u.id) : none }`; the existing `validates :owner, uniqueness: { scope: :name }` is REMOVED (the partial unique index replaces it — the validation is now wrong for multi-user); existing `has_many :reviews`, `ordered`, `full_name` are preserved"
  - "[ ] `app/controllers/concerns/current_user.rb` defines `current_user` (memoized; reads `session[:user_id]` and resolves to a `User` row), `signed_in?` (boolean), and `require_github_identity!` (redirects to `repositories_path` with a flash if not signed in — used in later phases; safe to declare now); uses `helper_method` so views can call `current_user` / `signed_in?`"
  - "[ ] `app/controllers/application_controller.rb` includes the `CurrentUser` concern; `BasicAuthProtected` stays"
  - "[ ] `app/controllers/sessions_controller.rb` exists with a `destroy` action that clears `session[:user_id]` and redirects to `repositories_path` with `flash[:notice] = 'Signed out.'`; the file is NOT routed in this phase (Phase 5 adds `DELETE /auth/github`); no other actions in this controller"
  - "[ ] `test/fixtures/users.yml` defines one user (`one`) with `github_id: 1001`, `github_login: 'alice'`, `name: 'Alice'`, `email: 'alice@example.com'`, `connected_at: <%= 1.day.ago %>`"
  - "[ ] `test/models/user_test.rb` covers: presence of `github_id` / `github_login`; uniqueness of `github_id`; encryption round-trip on `github_access_token` (set value, reload, assert equality; assert raw column is NOT the plaintext); `display_name` returns `name` when present, `\"@github_login\"` when nil; `dependent: :nullify` orphans repositories on user destroy"
  - "[ ] `test/models/repository_test.rb` is updated: the existing 'uniqueness scoped to owner and name' test is REPLACED with two tests — 'two different users can each connect acme/widget' (creates two users, each creates `acme/widget`, both succeed) and 'the same user cannot connect acme/widget twice' (one user creates `acme/widget` twice, the second raises `ActiveRecord::RecordNotUnique` due to the partial unique index); a new test covers `for_user` scope (creates repos for two users, asserts each user only sees their own)"
  - "[ ] `test/controllers/sessions_controller_test.rb` covers: GET on the (yet-unrouted) destroy is not tested; instead test the controller via the route added in Phase 5; in this phase, the test is a placeholder that asserts `SessionsController` is loadable and that the destroy action's body clears the session (use `Rails.application.routes.disable_clear_and_finalize = true` + a `with_routing` block, OR defer this test to Phase 5 — Phase 1 only requires the controller file exists and a model-level test passes)"
  - "[ ] `bin/rails test test/ engines/harness/test/` exits 0; 79 baseline runs preserved (no regression); all new tests in this phase pass"
  - "[ ] `bin/rails runner \"puts User.new.display_name.inspect; puts Repository.for_user(nil).to_sql\"` works (no exception, no SQL error)"
  - "[ ] No OmniAuth gem is added; no route is added for sessions; no view, controller (other than the three listed), job, or harness prompt file is touched in this phase"
completed_at: null
completed_by: null
---

# Phase 1: User model + session foundation

## User Goal

A human (developer, code reviewer) can click **Connect to GitHub**,
complete GitHub's OAuth consent, see a list of repos they have access
to, multi-select the ones they want opencode-reviewer to watch, and
hit **Connect selected**. Phases are slices of that single outcome.

## Context

Phase 1 lays the data + session substrate. No human can sign in yet
— Phase 1 only proves the `User` model, the encrypted token column,
the new `repositories.user_id` FK with partial unique indexes, the
`current_user` session helper, and a stub `SessionsController#destroy`
that clears the session. Every later phase builds on at least one of
these: OmniAuth callback (Phase 2) writes a `User` row; the connect
flow (Phase 3) reads `current_user`; the existing flows (Phase 4) are
scoped by `current_user`; disconnect (Phase 5) completes the
`SessionsController#destroy` body and routes it.

**User goal (inherited):** GitHub-OAuth-driven repo connection
per human user.

## Implementation Details

Three of the plan's 16 scope items land in this phase. Two open
decisions from the plan's `## Risks` are also closed here.

1. **Plan step 1 — `User` model + migration.**
   - Migration filename `db/migrate/20260613000003_create_users.rb`:
     ```ruby
     class CreateUsers < ActiveRecord::Migration[8.1]
       def change
         create_table :users do |t|
           t.bigint :github_id, null: false
           t.string :github_login, null: false
           t.string :name
           t.string :email
           t.string :avatar_url
           t.string :encrypted_github_access_token
           t.string :encrypted_github_scope
           t.datetime :connected_at
           t.timestamps
         end
         add_index :users, :github_id, unique: true
       end
     end
     ```
   - **Decision: Rails 8 auto-generates AR encryption keys.** No
     credentials setup in this phase. The `encrypted_` column prefix
     is the convention `encrypts :github_access_token` expects; Rails
     infers the column name. On first encryption use in dev/test,
     Rails generates keys and writes them to
     `tmp/<env>_encryption_keys.yml` with a warning. Production
     follow-up: pre-create keys via `bin/rails db:encryption:init`
     and store in credentials. (This decision closes the plan's
     "Active Record encryption keys" risk.)
   - `app/models/user.rb`:
     ```ruby
     class User < ApplicationRecord
       has_many :repositories, dependent: :nullify

       encrypts :github_access_token
       encrypts :github_scope

       validates :github_id, presence: true, uniqueness: true
       validates :github_login, presence: true

       def display_name
         name.presence || "@#{github_login}"
       end
     end
     ```
   - `dependent: :nullify` orphans repositories when a User is
     deleted; the env-token fallback (`ENV["GITHUB_TOKEN"]`) in
     `TriggerReviewJob` (Phase 4) keeps those rows runnable.

2. **Plan step 2 (partial) — `repositories.user_id` migration +
   partial unique indexes.**
   - Migration filename `db/migrate/20260613000004_add_user_to_repositories.rb`:
     ```ruby
     class AddUserToRepositories < ActiveRecord::Migration[8.1]
       def up
         add_reference :repositories, :user, foreign_key: true, null: true

         remove_index :repositories, name: "index_repositories_on_owner_and_name"

         add_index :repositories, [:owner, :name],
                   unique: true,
                   where: "user_id IS NULL",
                   name: "index_repositories_on_owner_name_orphan"

         add_index :repositories, [:user_id, :owner, :name],
                   unique: true,
                   where: "user_id IS NOT NULL",
                   name: "index_repositories_on_user_id_owner_name"
       end

       def down
         remove_index :repositories, name: "index_repositories_on_user_id_owner_name"
         remove_index :repositories, name: "index_repositories_on_owner_name_orphan"

         add_index :repositories, [:owner, :name],
                   unique: true,
                   name: "index_repositories_on_owner_and_name"

         remove_reference :repositories, :user, foreign_key: true
       end
     end
     ```
   - **Decision: partial unique indexes (close plan risk).** The
     `where:` clause on `add_index` is supported by both SQLite
     (the dev/test DB) and PostgreSQL (the production target).
     SQLite generates
     `CREATE UNIQUE INDEX ... ON repositories (owner, name) WHERE user_id IS NULL;`
     and the same DDL on PostgreSQL. No `NULLS NOT DISTINCT` needed.
   - **Remove `validates :owner, uniqueness: { scope: :name }`**
     from `Repository`. The validation assumed a global unique name
     — wrong for multi-user. The partial unique index is the source
     of truth; idempotency at the connect flow (Phase 3) uses
     `find_or_create_by(user_id:, owner:, name:)`.
   - `app/models/repository.rb` changes:
     - Add `belongs_to :user, optional: true` (the column is
       nullable; existing orphan rows from the manual-trigger build
       must keep working).
     - Add `scope :for_user, ->(u) { u ? where(user_id: u.id) : none }`.
     - Keep `has_many :reviews, dependent: :destroy`, `ordered`,
       `full_name`.
   - **Update `test/models/repository_test.rb`:** replace the existing
     "uniqueness scoped to owner and name" test with two tests that
     exercise the new partial unique index. The new tests must
     verify that `ActiveRecord::RecordNotUnique` is raised (the
     Rails 6+ behavior) when a single user tries to insert the same
     `(user_id, owner, name)` twice.

3. **Plan step 4 (partial) — `CurrentUser` concern + sessions.**
   - `app/controllers/concerns/current_user.rb`:
     ```ruby
     module CurrentUser
       extend ActiveSupport::Concern

       included do
         helper_method :current_user, :signed_in? if respond_to?(:helper_method)
       end

       private

       def current_user
         return @current_user if defined?(@current_user)
         @current_user = session[:user_id] && User.find_by(id: session[:user_id])
       end

       def signed_in?
         current_user.present?
       end

       def require_github_identity!
         return if signed_in?
         flash[:alert] = "Please connect to GitHub first."
         redirect_to repositories_path
       end
     end
     ```
   - `app/controllers/application_controller.rb`: add
     `include CurrentUser` (keep `include BasicAuthProtected`).
   - `app/controllers/sessions_controller.rb`: a single `#destroy`
     action that clears the session. **Not routed in this phase** —
     Phase 5 adds `DELETE /auth/github`. The file exists so the
     route has a target in Phase 5 and so `Rails.autoloaders` can
     resolve `SessionsController` cleanly.
     ```ruby
     class SessionsController < ApplicationController
       def destroy
         # Phase 5 replaces this body to also clear the encrypted
         # token via current_user.update!(github_access_token: nil).
         reset_session
         flash[:notice] = "Signed out."
         redirect_to repositories_path
       end
     end
     ```
   - The `test/controllers/sessions_controller_test.rb` is created
     in this phase with a single loadability test (the controller
     instantiates without error). Phase 5 expands the file with the
     full route-driven test.
   - The `User` fixture (`test/fixtures/users.yml`) is added with
     one row. Phase 5's integration test uses this fixture via
     `users(:one)`.

## Risks

- **Rails 8 encryption key auto-generation in tests.** Each test that
  uses `encrypts` may generate its own key set; this is fine (no
  cross-test leakage because each test runs in a transaction or
  truncates). But the warning Rails emits ("Active Record encryption
  keys are not configured") is noisy in test output. Acceptable for
  now; the follow-up to move keys into credentials will silence it.
- **Partial unique index + Rails 6+ `RecordNotUnique` error class.**
  Pre-Rails 6 used `ActiveRecord::RecordNotUnique` only for PostgreSQL
  / MySQL; SQLite raised `SQLite3::ConstraintException`. The
  acceptance criterion is "raises on duplicate" — either exception
  class works. Test asserts `assert_raises(ActiveRecord::RecordNotUnique,
  SQLite3::ConstraintException) do ... end` to be portable.
- **Migration ordering vs. existing data.** The
  `repositories_on_owner_and_name` unique index must be dropped
  before the new partial unique indexes are added. The `up` block
  sequences this correctly. But if any existing rows have the
  same `(owner, name)` (impossible because the existing index
  forbids it), the partial unique indexes will still pass — they
  only enforce uniqueness on rows that match the `WHERE` clause.
  The orphan `user_id IS NULL` rows keep their original uniqueness;
  no row conflicts.
- **`Rails.application.config.filter_parameters` does not yet filter
  `:github_access_token` or `:encrypted_github_access_token`.** The
  log output will leak tokens if any controller ever logs the
  parameter. Add to `config/initializers/filter_parameter_logging.rb`
  in Phase 2 (when the OmniAuth callback handles the token). Not
  blocking this phase because the token column isn't written yet.
- **Foreign key in migration.** `add_reference :repositories, :user,
  foreign_key: true` requires the `users` table to exist (it does
  — this migration runs after `20260613000003_create_users`). The
  `null: true` is critical for backwards compatibility with the
  existing `repositories` rows (which have no `user_id`).
- **`CurrentUser` concern order in `ApplicationController`.** Include
  it AFTER `BasicAuthProtected` — the basic auth gate runs first
  in production, then the session helper. The order is alphabetical
  by constant lookup but Rails resolves `included do ... end` blocks
  in source order. Place `include CurrentUser` directly after
  `include BasicAuthProtected` for readability.
- **`has_many :repositories, dependent: :nullify` on User.** When a
  User is destroyed, repositories lose their `user_id` and become
  orphans. The env-token fallback in `TriggerReviewJob` (Phase 4)
  handles orphans. But `Review#repository` is a `belongs_to` without
  `optional: true` — if a User is destroyed and a Repository is
  nullified, reviews are kept. Verify by the `dependent: :nullify`
  test (it should leave `Repository.find_by(...)` and its `reviews`
  intact).

## Verification

```bash
# 1. Migrations apply cleanly
bin/rails db:migrate
sqlite3 storage/development.sqlite3 ".schema users"
sqlite3 storage/development.sqlite3 ".schema repositories"

# 2. Rollback works
bin/rails db:rollback STEP=2
bin/rails db:migrate

# 3. User model encryption round-trip
bin/rails runner '
  u = User.create!(github_id: 9999, github_login: "tmp", name: "Tmp")
  u.update!(github_access_token: "secret-abc-123")
  u.reload
  puts "roundtrip: #{u.github_access_token == "secret-abc-123"}"
  puts "raw column: #{User.connection.select_value("select encrypted_github_access_token from users where id = #{u.id}")}"
  u.destroy
'

# 4. Repository migration is enforced
bin/rails runner '
  u = User.create!(github_id: 8888, github_login: "u1")
  Repository.create!(user: u, owner: "acme", name: "widget")
  begin
    Repository.create!(user: u, owner: "acme", name: "widget")
    puts "FAIL: duplicate insert succeeded"
  rescue => e
    puts "OK: duplicate rejected (#{e.class})"
  end
'

# 5. Model tests pass
bin/rails test test/models/

# 6. Full suite still green
bin/rails test test/ engines/harness/test/
```

Expected: 79 runs preserved (all green), plus the new model tests
(roughly 5-7 new assertions) within `test/models/`.

## Ralph Mini-Cycle Instructions

If executing this phase inside a Ralph loop:
1. Run `/b-build` against this phase file.
2. Run `/b-review` against this phase file.
3. If review creates an `iterate-*.md` artifact, run `/b-iterate`, then re-run `/b-review`.
4. Run `/b-save` to consolidate memory, draft commits, and phase state.
5. Run `/b-commit` to checkpoint durable state before `ralph_done`.
6. If incomplete, leave `status: in-progress` so the next iteration resumes here.
