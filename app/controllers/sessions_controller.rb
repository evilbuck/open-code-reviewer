class SessionsController < ApplicationController
  def destroy
    current_user&.update!(github_access_token: nil)
    reset_session
    flash[:notice] = "Disconnected from GitHub."
    redirect_to repositories_path
  end
end
