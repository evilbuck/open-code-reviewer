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
