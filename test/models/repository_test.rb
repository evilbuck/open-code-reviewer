require "test_helper"

class RepositoryTest < ActiveSupport::TestCase
  setup do
    @alice = User.create!(github_id: 2001, github_login: "alice")
    @bob   = User.create!(github_id: 2002, github_login: "bob")
  end

  test "valid with required attributes" do
    repo = Repository.new(owner: "acme", name: "widget")
    assert repo.valid?
  end

  test "invalid without owner" do
    repo = Repository.new(name: "widget")
    assert_not repo.valid?
    assert_includes repo.errors[:owner], "can't be blank"
  end

  test "invalid without name" do
    repo = Repository.new(owner: "acme")
    assert_not repo.valid?
    assert_includes repo.errors[:name], "can't be blank"
  end

  test "two different users can each connect acme/widget" do
    r1 = Repository.create!(owner: "acme", name: "widget", user: @alice)
    r2 = Repository.create!(owner: "acme", name: "widget", user: @bob)
    assert r1.persisted?
    assert r2.persisted?
    assert_not_equal r1.id, r2.id
  end

  test "same user cannot connect acme/widget twice" do
    Repository.create!(owner: "acme", name: "widget", user: @alice)

    assert_raises(ActiveRecord::RecordNotUnique, SQLite3::ConstraintException) do
      Repository.create!(owner: "acme", name: "widget", user: @alice)
    end
  end

  test "orphan rows (no user) still enforce unique (owner, name)" do
    # Use unique names to avoid collision with other tests
    Repository.create!(owner: "orphan-test", name: "unique-repo", user: nil)

    assert_raises(ActiveRecord::RecordNotUnique, SQLite3::ConstraintException) do
      Repository.create!(owner: "orphan-test", name: "unique-repo", user: nil)
    end
  end

  test "for_user scope returns only that user's repos" do
    r_alice_widget = Repository.create!(owner: "acme",    name: "widget", user: @alice)
    r_alice_gadget = Repository.create!(owner: "acme",    name: "gadget", user: @alice)
    r_bob_widget   = Repository.create!(owner: "globex",  name: "widget", user: @bob)
    r_orphan       = Repository.create!(owner: "noone",   name: "thing",  user: nil)

    alice_ids = Repository.for_user(@alice).pluck(:id)
    assert_equal [ r_alice_widget.id, r_alice_gadget.id ].sort, alice_ids.sort
    assert_not_includes alice_ids, r_bob_widget.id
    assert_not_includes alice_ids, r_orphan.id

    bob_ids = Repository.for_user(@bob).pluck(:id)
    assert_equal [ r_bob_widget.id ], bob_ids

    assert_empty Repository.for_user(nil)
  end

  test "ordered scope returns alpha by owner then name" do
    # Clean slate for this test to avoid pollution from other tests
    Repository.where(owner: ["zebra", "alpha"]).delete_all
    Repository.create!(owner: "zebra", name: "alpha", user: @alice)
    Repository.create!(owner: "alpha", name: "zebra", user: @alice)
    Repository.create!(owner: "alpha", name: "beta",  user: @alice)

    ordered = Repository.ordered.pluck(:owner, :name)
    assert_equal [ %w[alpha beta], %w[alpha zebra], %w[zebra alpha] ], ordered
  end

  test "full_name returns owner/name" do
    repo = Repository.new(owner: "acme", name: "widget")
    assert_equal "acme/widget", repo.full_name
  end
end
