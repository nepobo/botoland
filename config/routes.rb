Rails.application.routes.draw do
  devise_for :users
  authenticated :user do
    root "dashboard#index", as: :authenticated_root
    resource :settings, only: %i[edit update], controller: "user_settings"

    # Workspaces and ai_agents
    resources :workspaces do
      member do
        get "channels", to: "chatbot_channels#workspace_index", as: "channels"
      end

      resources :knowledge_bases do
        resources :documents, controller: "knowledge_base_documents", except: %i[index edit update] do
          member do
            post :reindex
          end
        end
      end

      resources :ai_agents, controller: "chatbots" do
        member do
          post :publish
          post :unpublish
        end

        # Documents
        resources :chatbot_documents, path: "documents", as: :documents do
          member do
            post :reindex
          end
        end

        # Test chat for the ai_agent
        resource :test_chat, only: [:show] do
          post :send_message
          post :stream_message
          delete :clear_history
        end

        # Channels
        resources :channels, controller: "chatbot_channels" do
          member do
            post :test_connection
            post :activate
            post :block
            post :send_message
            get  :lookup_max_chats
          end
        end

        # Statistics
        get :statistics, to: "chatbot_statistics#show"
      end

      # Workspace members
      resources :members, controller: "workspace_members", only: %i[index create update destroy]
    end

    namespace :admin do
      root "dashboard#index"
      resources :channel_message_logs, path: "channel-message-logs", only: [:index]
      resources :ai_agent_connections, path: "ai-providers", except: %i[show destroy] do
        member do
          post :test_connection
          post :toggle_block
        end
      end
      resources :users do
        member do
          post :toggle_platform_admin
          post :toggle_active
        end
      end
      resources :workspaces do
        member do
          post :toggle_active
        end
      end
    end
  end

  unauthenticated do
    root "home#index"
  end

  # Webhook endpoints (public, no authentication)
  namespace :webhooks do
    post "telegram/:id", to: "telegram#create"
    post "vk/:id", to: "vk#create"
    post "max/:id", to: "max#create"
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
end
