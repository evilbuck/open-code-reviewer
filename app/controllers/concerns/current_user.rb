module CurrentUser
  extend ActiveSupport::Concern

  included do
    helper_method :current_user, :signed_in? if respond_to?(:helper_method)
  end

  private

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = if session[:user_id]
      User.find_by(id: session[:user_id])
    end
  end

  def signed_in?
    current_user.present?
  end

  def require_github_identity!
    return if signed_in?

    flash[:alert] = "Please connect to GitHub first."
    redirect_to repositories_path
  end
end
