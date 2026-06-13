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
  rescue ActiveRecord::RecordNotUnique
    # Phase 1: the global uniqueness validation was removed in favor of a
    # partial unique index (different rules for orphan vs. user-owned rows).
    # Rescue the DB-level duplicate as a user-friendly validation error so
    # the existing form re-renders with a flash. This is the same UX the
    # old validation gave.
    @repository.errors.add(:owner, "has already been taken")
    render :new, status: :unprocessable_entity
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
