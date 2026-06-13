module Auth
  class CallbacksController < ApplicationController
    # Skip the basic auth gate so the OAuth callback can land without
    # pre-existing credentials (the whole point of OAuth is to GET
    # credentials).
    skip_before_action :authenticate_via_basic!, raise: false

    def github
      auth = request.env["omniauth.auth"]
      if auth.blank?
        return redirect_to(repositories_path,
          alert: "GitHub did not return credentials.")
      end

      user = User.find_or_initialize_by(github_id: auth["uid"])
      user.github_login       = auth.dig("info", "nickname") || auth.dig("info", "name")
      user.name               = auth.dig("info", "name")
      user.email              = auth.dig("info", "email")
      user.avatar_url         = auth.dig("info", "image")
      user.github_access_token = auth.dig("credentials", "token")
      user.github_scope        = Array(
        auth.dig("credentials", "scope") || auth.dig("extra", "scope")
      ).join(",")
      user.connected_at = Time.current
      user.save!

      session[:user_id] = user.id
      flash[:notice] = "Connected as @#{user.github_login}."
      redirect_to safe_omniauth_origin || repositories_path
    end

    private

    # Prevent open-redirect: only honor same-origin paths from
    # `omniauth.origin`. A malicious auth response can set origin to
    # any URL; the same-origin check is the only protection.
    def safe_omniauth_origin
      origin = request.env["omniauth.origin"]
      return nil if origin.blank?
      return nil unless origin.is_a?(String) && origin.start_with?("/")
      origin
    end
  end
end
