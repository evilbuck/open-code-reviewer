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
