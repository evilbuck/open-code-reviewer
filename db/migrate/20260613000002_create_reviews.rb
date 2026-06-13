class CreateReviews < ActiveRecord::Migration[8.1]
  def change
    create_table :reviews do |t|
      t.integer :repository_id, null: false
      t.integer :pr_number, null: false
      t.string :pr_title
      t.string :pr_url
      t.string :head_sha
      t.string :base_sha
      t.string :status, null: false, default: "pending"
      t.integer :harness_run_id
      t.text :summary
      t.text :error_message
      t.datetime :started_at
      t.datetime :finished_at

      t.timestamps

      t.index :repository_id
      t.index %i[repository_id pr_number created_at]
    end

    add_foreign_key :reviews, :repositories
  end
end
