class SessionsController < ApplicationController
  def destroy
    # Phase 5 replaces this body to also clear the encrypted token
    # via current_user.update!(github_access_token: nil).
    reset_session
    flash[:notice] = "Signed out."
    redirect_to repositories_path
  end
end
