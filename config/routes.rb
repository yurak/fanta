Rails.application.routes.draw do
  mount Rswag::Ui::Engine => '/api-docs'
  mount Rswag::Api::Engine => '/api-docs'
  get 'hello_world', to: 'hello_world#index'
  mount RailsAdmin::Engine => '/admin', as: 'rails_admin'
  devise_for :users, controllers: {
    confirmations: 'users/confirmations',
    passwords: 'users/passwords',
    registrations: 'users/registrations'
  }

  root to: 'welcome#index'

  devise_scope :user do
    get "users/confirmations", to: "users/confirmations#index"
    get "users/passwords"    , to: "users/passwords#index"
  end

  get 'welcome',  to: 'welcome#index'
  get 'about',    to: 'welcome#about'
  get 'contact',  to: 'welcome#contact'
  get 'fees',     to: 'welcome#fees'
  get 'guide',    to: 'welcome#guide'
  get 'rules',    to: 'welcome#rules'
  get 'terms',    to: 'welcome#terms'
  get 'oferta',   to: 'welcome#oferta'
  get 'privacy',  to: 'welcome#privacy'

  resources :joins, only: [:index, :show]
  resources :fanta_joins, only: [:create]
  resources :weekly_teams, only: [:show]

  namespace :manage do
    resources :leagues, only: [:index, :new, :create, :edit, :update, :show] do
      member do
        post :activate
        post :archive
        post :crown
        post :refresh
        post :add_team
      end
    end

    resources :joins, only: [:index] do
      member do
        post :approve
        post :reject
      end
    end

    resources :players, only: [:index, :create, :show, :edit, :update] do
      member do
        get :fotmob_search
        post :update_fotmob
      end
    end
    resources :club_transfers, only: [:index]
    resources :club_transfer_requests, only: [:index] do
      member do
        post :confirm
        post :reject
      end
    end
    resources :clubs, only: [:index, :show] do
      member do
        get :sync_squad
        post :create_players
      end
    end
    resources :national_teams, only: [:index, :show]
    resources :teams, only: [:index]
    resources :user_logos, only: [:index] do
      member do
        post :approve
        post :reject
      end
    end
    resources :users, only: [:index, :show, :update]
    resources :weekly_teams, only: [:index, :new, :create]
    resources :auctions, only: [:index]
    resources :champions, only: [:index]
    resources :tournament_rounds, only: [:index]
    resources :round_players, only: [:create, :edit, :update]
    resources :tournaments, only: [:index, :show, :edit, :update] do
      member do
        post :create_rounds
        post :apply_exchange
        post :import_calendar
      end
    end
  end

  get  'unsubscribe', to: 'subscriptions#unsubscribe', as: :unsubscribe
  post 'unsubscribe', to: 'subscriptions#confirm_unsubscribe'

  telegram_webhook Telegram::WebhookController
  # telegram_webhook Telegram::WebhookController, :mantra_prod

  match 'mcp', to: 'mcp#handle', via: %i[get post delete]
  resource :mcp_token, only: [:create, :update, :destroy]

  resources :articles

  resources :auction_rounds, only: [:show] do
    resources :auction_bids, only: [:update]
  end

  resources :auction_bids, only: [:show, :update] do
    member do
      post :submit
      post :generate
    end
  end

  resources :leagues, only: [:index, :show] do
    resources :auctions, only: [:index, :show, :update] do
      get :live, on: :member
      get :sales, on: :member
      get :purchases, on: :member
      get :drops, on: :member

      resources :transfers, only: [:index, :create, :destroy]
    end

    get :players, to: 'players#leagues_list', on: :member
    resources :results, only: [:index]
  end

  resources :links, only: [:index]

  resources :matches, only: [:show]

  resources :national_teams, only: [:show]

  resources :players, only: [:index, :show, :update] do
    resources :player_requests, only: [:new, :create]
  end

  get 'leaderboard', to: 'leaderboard#index'

  get 'dashboard', to: 'dashboard#index'

  get 'team_order', to: 'team_order#index'

  resources :player_bids, only: [:update]

  resources :match_players, only: [] do
    resources :substitutes, only: [:new, :create, :destroy]
  end

  resources :slots, only: [:index]

  resources :user_logos, only: %i[create destroy]

  resources :teams, only: [:show, :edit, :update, :create] do
    resources :lineups, only: [:show, :new, :create, :edit, :update] do
      collection { get :clone }
      member { post :fanta_copy }
    end
  end

  resources :wishlists, only: %i[index show]

  resources :tournaments, only: [:show] do
    resources :clubs, only: [:show]
    resources :divisions, only: [:index]
  end

  resources :tours, only: [:show, :update] do
    get :inject_scores, on: :member
    get :tournament_players, on: :member
    get :league_players, on: :member
  end

  resources :tournament_matches, only: [:edit, :update]

  resources :tournament_rounds, only: [:show, :edit, :update] do
    put :auto_close, on: :member
    put :tours_update, on: :member
    get :stats
    get :missed_players
    get :auto_subs
    get :generate_preview
    get :auto_subs_preview
    resources :round_players, only: [:index]
  end

  resources :users, only: [:show, :edit, :update] do
    get  :edit_avatar,      on: :member
    get  :new_avatar,       on: :member
    get  :new_name,         on: :member
    get  :site_config,      on: :member
    put  :new_update,       on: :member
    post :telegram_connect, on: :member
  end
  resources :users, only: [], path: :managers, as: :managers do
    get :show, on: :member, to: 'users#show_manager'
  end

  namespace :api do
    resources :leagues, only: [:index, :show] do
      resources :results, only: [:index]
      resources :teams, only: [:index]
      resources :tours, only: [:index]
      resources :auctions, only: [:index] do
        resources :sales, only: [:index], controller: 'auction_sales'
        resources :purchases, only: [:index], controller: 'auction_purchases'
        resource :drops, only: [:show, :update], controller: 'auction_drops'
      end
    end
    resources :matches, only: [:show]
    resources :player_bids, only: [:show]
    resources :players, only: [:index, :show] do
      get :stats, on: :member
      get :stats_export, on: :collection
    end
    get 'leaderboard', to: 'leaderboard#index'
    get 'dashboard', to: 'dashboard#show'
    get 'team_order', to: 'team_order#show'
    put 'team_order', to: 'team_order#update'
    namespace :sofascore do
      resources :matches, only: [:index, :create]
    end
    resources :seasons, only: [:index]
    resources :teams, only: [:show] do
      get :matches, on: :member
      get :transfers, on: :member
    end
    resources :tours, only: [:show] do
      get :stats, on: :member
    end
    resources :tournaments, only: [:index] do
      resources :divisions, only: [:index]
    end
    resources :wishlists, only: %i[index show update]
    resources :wishlist_players, only: %i[create destroy]
    resources :tournament_rounds, only: [] do
      resources :round_players, only: [:index] do
        get :meta, on: :collection
        get :teams, on: :member
      end
    end
  end

  get '*path' => redirect('/')
end
