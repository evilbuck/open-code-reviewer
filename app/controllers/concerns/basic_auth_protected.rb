module BasicAuthProtected
  extend ActiveSupport::Concern

  included do
    before_action :authenticate_via_basic!, unless: -> { request.format.html? && session[:user_id].present? }
  end

  private

  def authenticate_via_basic!
    return unless Rails.env.production?

    user = ENV["REVIEWER_USER"].to_s
    pass = ENV["REVIEWER_PASSWORD"].to_s
    if user.empty? || pass.empty?
      render plain: "REVIEWER_USER / REVIEWER_PASSWORD env vars are required in production",
             status: :service_unavailable
      return
    end
    authenticate_or_request_with_http_basic("opencode-reviewer") do |u, p|
      ActiveSupport::SecurityUtils.secure_compare(u, user) &
        ActiveSupport::SecurityUtils.secure_compare(p, pass)
    end
  end
end
