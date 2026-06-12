module Harness
  # Engine-internal base controller. Inherits directly from
  # ActionController::Base so the engine has no host-app dependencies
  # (gem-extractable). If a host app needs a shared layout / auth, mount
  # the engine routes under a custom controller that prepends its own
  # filters.
  class ApplicationController < ActionController::Base
    helper Rails.application.routes.url_helpers if Rails.application

    # HTTP Basic Auth in production. Bypass in dev/test.
    before_action :authenticate_admin!

    private

    def authenticate_admin!
      return if Rails.env.development? || Rails.env.test?
      return if request.local? && !Rails.env.production?

      user = ENV["HARNESS_ADMIN_USER"].presence
      password = ENV["HARNESS_ADMIN_PASSWORD"].presence
      if user.blank? || password.blank?
        # No credentials configured — allow access in non-production;
        # block with a clear error in production.
        return unless Rails.env.production?
        render plain: "harness admin disabled: set HARNESS_ADMIN_USER + HARNESS_ADMIN_PASSWORD", status: :service_unavailable
        return
      end

      authenticate_or_request_with_http_basic("Harness Admin") do |u, p|
        ActiveSupport::SecurityUtils.secure_compare(u, user) &&
          ActiveSupport::SecurityUtils.secure_compare(p, password)
      end
    end
  end
end
