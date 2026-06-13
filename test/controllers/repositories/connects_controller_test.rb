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
      # Pagination: the controller walks client.last_response.rels[:next];
      # the fake returns no next page so it stops after the first batch.
      @fake_client.define_singleton_method(:last_response) { nil }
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
      # Destroy repos directly (real DELETE) rather than relying on
      # User's dependent: :nullify, which would orphan (owner, name)
      # rows and collide with other tests' fixtures via the partial
      # unique index on repositories(owner, name) WHERE user_id IS NULL.
      Repository.where(user_id: @user&.id).destroy_all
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

    test "GET index pages through GitHub and caps at REPOS_LIMIT" do
      sign_in_as(@user)

      # Build pages of 100 repos each; the 4th page is the tail.
      # REPOS_LIMIT (300) should stop fetching after page 3, even
      # though a 4th page is available.
      pages = (0..3).map do |page_idx|
        (0...100).map do |i|
          OpenStruct.new(
            owner: OpenStruct.new(login: "p#{page_idx}"),
            name: "repo#{i}",
            default_branch: "main"
          )
        end
      end

      fake = Object.new
      page_idx_ref = [ 0 ]
      fake.define_singleton_method(:repositories) do |*_args|
        page_idx_ref[0] = 0
        pages[0]
      end

      next_rel = Object.new
      next_rel.define_singleton_method(:get) do
        page_idx_ref[0] += 1
        OpenStruct.new(data: pages[page_idx_ref[0]] || [])
      end

      # last_response returns an object with a :next rel while more
      # pages remain, so the controller keeps walking.
      last_resp = Object.new
      last_resp.define_singleton_method(:rels) do
        page_idx_ref[0] < pages.size - 1 ? { next: next_rel } : {}
      end
      fake.define_singleton_method(:last_response) { last_resp }

      captured_writer = ->(v) { @captured_token = v }
      Octokit::Client.define_singleton_method(:new) do |**opts|
        captured_writer.call(opts[:access_token])
        fake
      end

      get repositories_connect_path
      assert_response :ok
      # 300 <li> rows exactly, not 400 — the cap stopped the walk.
      assert_select "ul.repos li", Repositories::ConnectsController::REPOS_LIMIT
      assert_match(/capped at/, response.body)
    end

    test "Octokit client is constructed with the user's per-user token" do
      sign_in_as(@user)
      get repositories_connect_path
      assert_equal "gho_test_token", @captured_token
    end
  end
end
