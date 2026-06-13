class ReviewsController < ApplicationController
  def index
    @reviews = Review.recent.limit(50)
  end

  def show
    @review = Review.find(params[:id])
  end
end
