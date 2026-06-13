require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "valid with required attributes" do
    u = User.new(github_id: 1234, github_login: "bob")
    assert u.valid?, u.errors.full_messages.inspect
  end

  test "invalid without github_id" do
    u = User.new(github_login: "bob")
    assert_not u.valid?
    assert_includes u.errors[:github_id], "can't be blank"
  end

  test "invalid without github_login" do
    u = User.new(github_id: 1234)
    assert_not u.valid?
    assert_includes u.errors[:github_login], "can't be blank"
  end

  test "github_id must be unique" do
    User.create!(github_id: 5000, github_login: "first")
    dup = User.new(github_id: 5000, github_login: "second")
    assert_not dup.valid?
    assert_includes dup.errors[:github_id], "has already been taken"
  end

  test "github_access_token is encrypted at rest" do
    u = users(:one)
    u.update!(github_access_token: "gho_secret_token_value")
    raw = User.connection.select_value(
      "select encrypted_github_access_token from users where id=#{u.id}"
    ).to_s
    assert_not_includes raw, "gho_secret_token_value",
      "raw column must not contain plaintext; got #{raw.inspect}"
    assert_equal "gho_secret_token_value", u.reload.github_access_token
  end

  test "github_scope is encrypted at rest" do
    u = users(:one)
    u.update!(github_scope: "repo read:user")
    raw = User.connection.select_value(
      "select encrypted_github_scope from users where id=#{u.id}"
    ).to_s
    assert_not_includes raw, "repo read:user",
      "raw column must not contain plaintext; got #{raw.inspect}"
    assert_equal "repo read:user", u.reload.github_scope
  end

  test "display_name returns name when present" do
    assert_equal "Alice", users(:one).display_name
  end

  test "display_name falls back to @github_login when name is nil" do
    u = User.new(github_id: 9, github_login: "ghost")
    assert_equal "@ghost", u.display_name
  end

  test "destroying a user nullifies associated repositories" do
    u = users(:one)
    repo = Repository.create!(owner: "acme", name: "widget", user: u)
    u.destroy!
    assert_nil repo.reload.user_id
    assert Repository.exists?(repo.id)
  end
end
