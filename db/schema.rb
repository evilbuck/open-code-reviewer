# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_06_13_000002) do
  create_table "harness_prompt_versions", force: :cascade do |t|
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at"
    t.string "format", default: "text", null: false
    t.string "notes"
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.integer "version", null: false
    t.index ["slug", "version"], name: "index_harness_prompt_versions_on_slug_and_version", unique: true
    t.index ["slug"], name: "index_harness_prompt_versions_on_slug"
  end

  create_table "harness_run_steps", force: :cascade do |t|
    t.integer "completion_tokens"
    t.decimal "cost_usd", precision: 12, scale: 6
    t.datetime "created_at", null: false
    t.string "error_class"
    t.text "error_message"
    t.datetime "finished_at"
    t.json "input"
    t.integer "latency_ms"
    t.string "model", null: false
    t.string "name", null: false
    t.text "output"
    t.integer "position", null: false
    t.json "predecessor_ids", default: [], null: false
    t.string "prompt_slug", null: false
    t.integer "prompt_tokens"
    t.integer "prompt_version", null: false
    t.integer "run_id", null: false
    t.datetime "started_at"
    t.datetime "updated_at", null: false
    t.index ["prompt_slug"], name: "index_harness_run_steps_on_prompt_slug"
    t.index ["run_id", "position"], name: "index_harness_run_steps_on_run_id_and_position", unique: true
    t.index ["run_id"], name: "index_harness_run_steps_on_run_id"
  end

  create_table "harness_runs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "error_class"
    t.text "error_message"
    t.datetime "finished_at"
    t.json "input"
    t.datetime "started_at"
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.string "workflow_slug", null: false
    t.index ["created_at"], name: "index_harness_runs_on_created_at"
    t.index ["status"], name: "index_harness_runs_on_status"
    t.index ["workflow_slug"], name: "index_harness_runs_on_workflow_slug"
  end

  create_table "repositories", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "default_branch", default: "main", null: false
    t.string "name", null: false
    t.string "owner", null: false
    t.datetime "updated_at", null: false
    t.index ["owner", "name"], name: "index_repositories_on_owner_and_name", unique: true
  end

  create_table "reviews", force: :cascade do |t|
    t.string "base_sha"
    t.datetime "created_at", null: false
    t.text "error_message"
    t.datetime "finished_at"
    t.integer "harness_run_id"
    t.string "head_sha"
    t.integer "pr_number", null: false
    t.string "pr_title"
    t.string "pr_url"
    t.integer "repository_id", null: false
    t.datetime "started_at"
    t.string "status", default: "pending", null: false
    t.text "summary"
    t.datetime "updated_at", null: false
    t.index ["repository_id", "pr_number", "created_at"], name: "index_reviews_on_repository_id_and_pr_number_and_created_at"
    t.index ["repository_id"], name: "index_reviews_on_repository_id"
  end

  add_foreign_key "harness_run_steps", "harness_runs", column: "run_id"
  add_foreign_key "reviews", "repositories"
end
