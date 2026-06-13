class CreateRepositories < ActiveRecord::Migration[8.1]
  def change
    create_table :repositories do |t|
      t.string :owner, null: false
      t.string :name, null: false
      t.string :default_branch, null: false, default: "main"

      t.timestamps

      t.index %i[owner name], unique: true
    end
  end
end
