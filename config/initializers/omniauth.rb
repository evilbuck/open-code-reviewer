# frozen_string_literal: true
# OmniAuth — Phase 2 of github-oauth-connect.
#
# The github strategy is wired into the Rack middleware stack via
# OmniAuth::Builder. The provider block uses ENV first (dev / test /
# production-with-env) and falls back to credentials.
#
# Request phase is POST-only — enforced at the OmniAuth config
# layer (belt-and-suspenders) AND by the
# omniauth-rails_csrf_protection gem (controller layer).
# The test env turns on test_mode; tests fill
# OmniAuth.config.mock_auth[:github] per-case.

github_client_id = ENV.fetch("GITHUB_CLIENT_ID") {
  Rails.application.credentials.dig(:github, :client_id)
}
github_client_secret = ENV.fetch("GITHUB_CLIENT_SECRET") {
  Rails.application.credentials.dig(:github, :client_secret)
}

if github_client_id.blank? || github_client_secret.blank?
  Rails.logger.warn(
    "[omniauth] GITHUB_CLIENT_ID / GITHUB_CLIENT_SECRET are not configured. " \
    "The /auth/github request phase will fail until both are set " \
    "(env vars or Rails credentials)."
  )
end

Rails.application.config.middleware.use OmniAuth::Builder do
  provider :github,
           github_client_id,
           github_client_secret,
           scope: "repo"
end

OmniAuth.config.allowed_request_methods = [:post]
OmniAuth.config.silence_get_warning = true
if Rails.env.test?
  OmniAuth.config.test_mode = true
  # Tests fill OmniAuth.config.mock_auth[:github] per-case.
end
