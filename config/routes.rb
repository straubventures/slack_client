Rails.application.routes.draw do
  # Health check
  get "up" => "rails/health#show", as: :rails_health_check

  # Slack integration
  post "slack/commands", to: "slack#commands"
  post "slack/interactions", to: "slack#interactions"

  # API endpoints for inspection / admin
  namespace :api do
    resources :feature_requests, only: %i[index show] do
      resources :feature_runs, only: %i[index show]
      resources :audit_events, only: :index
    end
    resources :repo_policies, only: %i[index show create update]
  end

end
