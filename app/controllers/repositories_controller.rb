class RepositoriesController < ApplicationController
  def index
    @repositories = Repository.ordered
  end

  def destroy
    repository = Repository.find(params[:id])
    repository.destroy
    flash[:notice] = "Repository removed."
    redirect_to repositories_path
  end
end
