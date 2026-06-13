class RepositoriesController < ApplicationController
  def index
    @repositories = current_user ? current_user.repositories.ordered : Repository.none
  end

  def destroy
    repository = current_user.repositories.find(params[:id])
    repository.destroy
    flash[:notice] = "Repository removed."
    redirect_to repositories_path
  end
end
