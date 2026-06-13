Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # OmniAuth — Phase 2 of github-oauth-connect.
  # The omniauth-rails_csrf_protection gem does NOT auto-route: it only
  # sets OmniAuth.config.request_validation_phase (a token verifier) that
  # runs inside the OmniAuth request-phase middleware. The /auth/:provider
  # request phase is handled by OmniAuth::Builder middleware (in
  # config/initializers/omniauth.rb), but the /auth/:provider/callback
  # URL still needs a Rails route to reach the controller action.
  # We only have one provider (github), so a literal route suffices.
  match "/auth/:provider/callback",
        to: "auth/callbacks#github",
        via: [ :get, :post ],
        constraints: { provider: /github/ },
        as: :auth_callback
  get "/auth/failure", to: "auth/failures#failure", as: :auth_failure
  # Phase 5: Disconnect — clear token and sign out.
  delete "/auth/github", to: "sessions#destroy", as: :disconnect_github

  # Repositories::ConnectsController (Phase 3):
  # GET /repositories/connect  -> ConnectsController#index
  # POST /repositories/connect -> ConnectsController#create
  scope path: "repositories", module: "repositories" do
    get  "connect", to: "connects#index",  as: :repositories_connect
    post "connect", to: "connects#create"
  end

  root "pull_requests#index"
  resources :pull_requests, only: [ :index, :create ]
  resources :reviews,       only: [ :index, :show ]
  resources :repositories
  mount Harness::Engine => "/harness"
end
