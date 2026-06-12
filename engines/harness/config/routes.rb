Harness::Engine.routes.draw do
  root to: "runs#index"

  # Use slug as the URL param for prompt_versions so the editor URL is
  # /prompt_versions/review.summary/edit. The slug constraint allows dots
  # because prompt slugs are "<category>.<slug>".
  resources :prompt_versions, only: [ :index, :edit, :update ], param: :slug, constraints: { slug: %r{[^/]+} }
  resources :runs, only: [ :index, :show ]

  get "up" => "rails/health#show", as: :health_check
end

