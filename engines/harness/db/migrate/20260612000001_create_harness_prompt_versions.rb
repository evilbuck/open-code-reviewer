class CreateHarnessPromptVersions < ActiveRecord::Migration[8.1]
  def change
    create_table :harness_prompt_versions do |t|
      t.string :slug, null: false
      t.integer :version, null: false
      t.text :body, null: false
      t.string :format, null: false, default: "text"
      t.datetime :expires_at
      t.string :notes
      t.timestamps
    end

    add_index :harness_prompt_versions, [ :slug, :version ], unique: true
    add_index :harness_prompt_versions, :slug
  end
end
