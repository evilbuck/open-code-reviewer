require "test_helper"

class GithubOauthFlowTest < ActionDispatch::IntegrationTest
  parallelize(workers: 1)
  self.use_transactional_tests = false

  setup do
    OmniAuth.config.test_mode = true
    OmniAuth.config.allowed_request_methods = [:post]
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github",
      uid: "8001",
      info: {
        nickname: "alice-oauth",
        name: "Alice OAuth",
        email: "alice-oauth@example.com",
        image: "https://avatars.githubusercontent.com/u/8001"
      },
      credentials: {
        token: "gho_integration_token_xyz",
        scope: "repo"
      }
    )
  end

  teardown do
    OmniAuth.config.mock_auth[:github] = nil
    User.where(github_id: "8001").delete_all
  end

  test "unauthenticated user sees the Sign in button on /repositories" do
    get repositories_path
    assert_response :ok
    # button_to renders a <form action="/auth/github" method="post"> with
    # a <button type="submit">Sign in with GitHub</button> inside.
    assert_select "form[action='/auth/github'][method='post']"
    assert_select "form[action='/auth/github'] button[type='submit']",
                  text: /Sign in with GitHub/
  end

  test "signing in via the form sets current_user and stores the encrypted token" do
    # Step 1: visit the repos page unauthenticated
    get repositories_path
    assert_nil session[:user_id]

    # Step 2: click the Sign in button (POST /auth/github). In test mode
    # OmniAuth short-circuits to the mock and follows the redirect chain
    # to the callback URL.
    post "/auth/github"
    # Follow any redirect chain (request -> callback)
    while redirect?
      follow_redirect!
    end

    # Step 3: current_user is now populated
    user = User.find_by!(github_id: "8001")
    assert_equal user.id, session[:user_id]

    # Step 4: the encrypted token round-trips
    assert_equal "gho_integration_token_xyz", user.github_access_token

    # Step 5: subsequent requests are authenticated — the layout
    # renders the @<login> indicator instead of the sign-in button.
    get repositories_path
    assert_response :ok
    assert_select "span.current-user", /@alice-oauth/
    assert_select "form[action='/auth/github']", false,
      "Sign in form must not render when already signed in"
  end
end
