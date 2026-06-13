# frozen_string_literal: true

require "test_helper"

class RepositoriesControllerTest < ActionDispatch::IntegrationTest
  parallelize(workers: 1)
  self.use_transactional_tests = false

  setup do
    # no-op; repos created per-test
  end

  teardown do
    Repository.delete_all
  end

  test "index lists repositories" do
    r1 = Repository.create!(owner: "acme", name: "widget")
    r2 = Repository.create!(owner: "globex", name: "gadget")

    get repositories_path

    assert_response :ok
    assert_select "li", /acme\/widget/
    assert_select "li", /globex\/gadget/
  end

  test "new renders form" do
    get new_repository_path

    assert_response :ok
    assert_select "form"
    assert_select "input[name='repository[owner]']"
    assert_select "input[name='repository[name]']"
  end

  test "create with valid params persists and redirects" do
    post repositories_path, params: {
      repository: { owner: "newowner", name: "newrepo" }
    }

    assert_redirected_to repositories_path
    assert Repository.where(owner: "newowner", name: "newrepo").exists?
  end

  test "create with duplicate [owner, name] re-renders new with errors" do
    Repository.create!(owner: "dup", name: "repo")

    post repositories_path, params: {
      repository: { owner: "dup", name: "repo" }
    }

    assert_response :unprocessable_entity
    assert_includes response.body, "has already been taken"
  end

  test "destroy removes the row and redirects" do
    repo = Repository.create!(owner: "temp", name: "delete-me")

    delete repository_path(repo)

    assert_redirected_to repositories_path
    assert_not Repository.find_by(id: repo.id)
  end
end
