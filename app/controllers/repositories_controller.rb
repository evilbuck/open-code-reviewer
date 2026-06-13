class RepositoriesController < ApplicationController
  def index
    @repositories = Repository.ordered
  end

  def new
    @repository = Repository.new
  end

  def create
    @repository = Repository.new(repository_params)

    if @repository.save
      flash[:notice] = "Repository added."
      redirect_to repositories_path
    else
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    repository = Repository.find(params[:id])
    repository.destroy
    flash[:notice] = "Repository removed."
    redirect_to repositories_path
  end

  private

  def repository_params
    params.require(:repository).permit(:owner, :name, :default_branch)
  end
end
