class CreateHarnessRunSteps < ActiveRecord::Migration[8.1]
  def change
    create_table :harness_run_steps do |t|
      t.references :run, null: false, foreign_key: { to_table: :harness_runs }
      t.string :name, null: false
      t.integer :position, null: false
      t.json :predecessor_ids, null: false, default: []
      t.string :prompt_slug, null: false
      t.integer :prompt_version, null: false
      t.string :model, null: false
      t.json :input
      t.text :output
      t.integer :prompt_tokens
      t.integer :completion_tokens
      t.decimal :cost_usd, precision: 12, scale: 6
      t.integer :latency_ms
      t.string :error_class
      t.text :error_message
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
    end

    add_index :harness_run_steps, [ :run_id, :position ], unique: true
    add_index :harness_run_steps, :prompt_slug
  end
end
