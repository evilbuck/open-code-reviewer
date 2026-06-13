require "test_helper"

class RepositoryTest < ActiveSupport::TestCase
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

  test "uniqueness scoped to owner and name" do
    Repository.create!(owner: "acme", name: "widget")

    dup = Repository.new(owner: "acme", name: "widget")
    assert_not dup.valid?
    assert_includes dup.errors[:owner], "has already been taken"

    same_owner_diff_name = Repository.new(owner: "acme", name: "gadget")
    assert same_owner_diff_name.valid?

    diff_owner_same_name = Repository.new(owner: "globex", name: "widget")
    assert diff_owner_same_name.valid?
  end

  test "ordered scope returns alpha by owner then name" do
    Repository.create!(owner: "zebra", name: "alpha")
    Repository.create!(owner: "alpha", name: "zebra")
    Repository.create!(owner: "alpha", name: "beta")

    ordered = Repository.ordered.pluck(:owner, :name)
    assert_equal [ %w[alpha beta], %w[alpha zebra], %w[zebra alpha] ], ordered
  end

  test "full_name returns owner/name" do
    repo = Repository.new(owner: "acme", name: "widget")
    assert_equal "acme/widget", repo.full_name
  end
end
