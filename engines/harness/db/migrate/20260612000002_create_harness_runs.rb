class CreateHarnessRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :harness_runs do |t|
      t.string :workflow_slug, null: false
      t.string :status, null: false, default: "pending"
      t.json :input
      t.datetime :started_at
      t.datetime :finished_at
      t.string :error_class
      t.text :error_message
      t.timestamps
    end

    add_index :harness_runs, :workflow_slug
    add_index :harness_runs, :status
    add_index :harness_runs, :created_at
  end
end
