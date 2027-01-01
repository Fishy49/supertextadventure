# frozen_string_literal: true

Rails.application.routes.draw do
  root "sessions#new"

  get "setup", to: "setup#index", as: :setup
  post "setup/save", to: "setup#save", as: :save_setup

  resources :setup_tokens, only: [:index, :create, :destroy]

  resources :users
  get "activate/:code", to: "users#activate", as: :user_activation

  resources :sessions, only: %i[new create destroy]

  get "games/list", to: "games#list", as: :games_list

  resources :games do
    patch "current-context", to: "games/current_context#update", as: :update_context
    get "current-context/edit", to: "games/current_context#edit", as: :edit_context

    member do
      get "debug_state"
      patch "debug_state", action: :update_debug_state
    end
  end

  get "games/:id/lobby", to: "games#lobby", as: :game_lobby
  patch "games/:id/join", to: "games#join", as: :join_game

  patch "game_users/:id", to: "game_users#update", as: :game_user
  patch "game_users/:game_id/mute-or-unmute", to: "game_users#mute_or_unmute_all_players", as: :game_users_mute_or_unmute

  get "messages", to: "messages#index", as: :messages
  post "messages", to: "messages#create", as: :create_message

  get "signup", to: "users#new", as: :signup
  get "login", to: "sessions#new", as: :login
  get "logout", to: "sessions#destroy", as: :logout

  get "tavern", to: "games#index", as: :tavern

  resources :worlds

  unless Rails.env.production?
    namespace :dev do
      resource :game, only: %i[show destroy], controller: "game"
    end
  end
end
