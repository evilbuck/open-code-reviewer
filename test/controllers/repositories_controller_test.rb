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
    user = User.create!(github_id: 7001, github_login: "repolist", github_access_token: "gho_t")
    OmniAuth.config.test_mode = true
    OmniAuth.config.allowed_request_methods = [:post]
    OmniAuth.config.silence_get_warning = true
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github", uid: "7001",
      info: { nickname: "repolist" },
      credentials: { token: "gho_t" }
    )
    post "/auth/github"
    while redirect?
      follow_redirect!
    end
    Repository.create!(user: user, owner: "acme", name: "widget")
    Repository.create!(user: user, owner: "globex", name: "gadget")

    get repositories_path
    assert_response :ok
    assert_select "li", /acme\/widget/
    assert_select "li", /globex\/gadget/
  ensure
    OmniAuth.config.mock_auth[:github] = nil
    user&.destroy!
  end

  test "index shows Connect more repos when signed in" do
    user = User.create!(github_id: 7000, github_login: "indextest",
                        github_access_token: "gho_t")
    post "/auth/github"
    while redirect?
      follow_redirect!
    end
    get repositories_path
    assert_response :ok
    assert_select "a[href='#{repositories_connect_path}']",
                  text: /Connect more repos/
  ensure
    user&.destroy!
  end

  test "index shows sign-in prompt when not signed in" do
    get repositories_path
    assert_response :ok
    # The layout's button_to "Sign in with GitHub" lives in the
    # <nav>, and the index view's text "Sign in with GitHub to
    # connect repositories." is on the page.
    assert_select "p", text: /Sign in with GitHub to connect repositories\./
  end

  test "destroy removes the row and redirects" do
    user = User.create!(github_id: 7002, github_login: "repodel", github_access_token: "gho_t")
    OmniAuth.config.test_mode = true
    OmniAuth.config.allowed_request_methods = [:post]
    OmniAuth.config.silence_get_warning = true
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github", uid: "7002",
      info: { nickname: "repodel" },
      credentials: { token: "gho_t" }
    )
    post "/auth/github"
    while redirect?
      follow_redirect!
    end
    repo = Repository.create!(user: user, owner: "temp", name: "delete-me")
    delete repository_path(repo)
    assert_redirected_to repositories_path
    assert_not Repository.find_by(id: repo.id)
  ensure
    OmniAuth.config.mock_auth[:github] = nil
    user&.destroy!
  end
end
