require "test_helper"
require "ostruct"

module Repositories
  class ConnectsControllerTest < ActionDispatch::IntegrationTest
    parallelize(workers: 1)
    self.use_transactional_tests = false

    setup do
      @user = User.create!(github_id: 1100, github_login: "connector",
                           github_access_token: "gho_test_token")
      acme = OpenStruct.new(
        owner: OpenStruct.new(login: "acme"),
        name: "widget",
        default_branch: "main"
      )
      globex = OpenStruct.new(
        owner: OpenStruct.new(login: "globex"),
        name: "gadget",
        default_branch: "develop"
      )
      zenith = OpenStruct.new(
        owner: OpenStruct.new(login: "zenith"),
        name: "platform",
        default_branch: "main"
      )

      # Use local-variable captures for the closure so instance-variable
      # lookups in the block don't bind to the wrong `self` (the
      # Octokit::Client singleton / the @fake_client when called from
      # the test, respectively).
      @fake_client = Object.new
      @fake_client.define_singleton_method(:repositories) do |*_args|
        [ acme, globex, zenith ]
      end
      stub = @fake_client
      @captured_token = nil
      captured_writer = ->(v) { @captured_token = v }
      Octokit::Client.define_singleton_method(:new) do |**opts|
        captured_writer.call(opts[:access_token])
        stub
      end

      # Set up OmniAuth in test mode so we can drive the callback to
      # get a real session[:user_id] = @user.id.
      OmniAuth.config.test_mode = true
      OmniAuth.config.allowed_request_methods = [:post]
      OmniAuth.config.silence_get_warning = true
      OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
        provider: "github",
        uid: "1100",
        info: {
          nickname: "connector",
          name: "Connector",
          email: "connector@example.com"
        },
        credentials: { token: "gho_test_token", scope: "repo" }
      )
    end

    teardown do
      User.where(github_id: 1100).destroy_all
      OmniAuth.config.mock_auth[:github] = nil
      if Object.const_defined?(:Octokit) && defined?(Rails)
        silence_warnings { load "octokit.rb" } rescue nil
      end
    end

    # Drive the OmniAuth callback to set session[:user_id] = @user.id.
    def sign_in_as(user)
      post "/auth/github"
      while redirect?
        follow_redirect!
      end
      assert_equal user.id, session[:user_id], "Sign-in should set session[:user_id]"
    end

    test "GET index without auth redirects to repositories_path" do
      get repositories_connect_path
      assert_redirected_to repositories_path
      assert_match(/connect to GitHub/i, flash[:alert].to_s)
    end

    test "GET index with auth renders 200 and shows the repos" do
      sign_in_as(@user)
      Repository.create!(user: @user, owner: "acme", name: "widget")
      get repositories_connect_path
      assert_response :ok
      assert_select "li", /acme\/widget/
      assert_select "li", /globex\/gadget/
      assert_select "li", /zenith\/platform/
    end

    test "GET index pre-checks already-connected repos" do
      sign_in_as(@user)
      Repository.create!(user: @user, owner: "acme", name: "widget")
      get repositories_connect_path
      assert_response :ok
      assert_select "input#repos_0_selected[checked]"
    end

    test "POST create with one selected repo creates a Repository" do
      sign_in_as(@user)
      assert_difference -> { Repository.where(user_id: @user.id).count }, 1 do
        post repositories_connect_path, params: {
          repos: { "0" => { selected: "1", owner: "newowner",
                             name: "newrepo", default_branch: "main" } }
        }
      end
      assert_redirected_to repositories_path
      assert Repository.exists?(user_id: @user.id, owner: "newowner", name: "newrepo")
    end

    test "POST create is idempotent on a re-selected already-connected repo" do
      sign_in_as(@user)
      Repository.create!(user: @user, owner: "acme", name: "widget")
      assert_no_difference -> { Repository.where(user_id: @user.id).count } do
        post repositories_connect_path, params: {
          repos: { "0" => { selected: "1", owner: "acme", name: "widget",
                             default_branch: "main" } }
        }
      end
    end

    test "POST create with no repos selected creates 0 new rows" do
      sign_in_as(@user)
      assert_no_difference "Repository.count" do
        post repositories_connect_path, params: { repos: {} }
      end
    end

    test "GET index under Octokit::Unauthorized renders with a flash" do
      sign_in_as(@user)
      @fake_client.define_singleton_method(:repositories) do |*_args|
        raise Octokit::Unauthorized.new(status: 401)
      end
      get repositories_connect_path
      assert_response :ok
      assert_match(/token was revoked/i, flash[:alert].to_s)
    end

    test "Octokit client is constructed with the user's per-user token" do
      sign_in_as(@user)
      get repositories_connect_path
      assert_equal "gho_test_token", @captured_token
    end
  end
end
