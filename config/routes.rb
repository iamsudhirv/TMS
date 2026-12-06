require "sidekiq/web"

Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  devise_for :users, skip: :registrations, controllers: { sessions: "devise/sessions" }
  get "register", to: "registrations#new", as: :new_registration
  post "register", to: "registrations#create", as: :registrations

  get "invitations/accept/:token", to: "invitation_acceptances#show", as: :invitation_acceptance
  post "invitations/accept/:token", to: "invitation_acceptances#create"

  authenticate :user, ->(user) { user.super_admin? } do
    mount Sidekiq::Web => "/sidekiq"
  end

  # Development only: an inbox for every email the app sends (password resets, invitations, notifications).
  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  # "/" is always the public home page (the logo links here); signing in lands on /dashboard.
  root "home#show"
  get "pricing", to: "pricing#show", as: :pricing
  get "dashboard", to: "dashboard#show", as: :dashboard

  resource :organization, only: %i[show edit update destroy] do
    patch :suspend
    patch :reactivate
  end
  namespace :organizations do
    resource :settings, only: %i[edit update]
  end
  post "switch/:slug", to: "organization_switches#create", as: :switch_organization

  resources :members, only: %i[index edit update] do
    member do
      patch :deactivate
      patch :activate
    end
  end
  resources :invitations, only: %i[new create destroy] do
    post :resend, on: :member
  end
  resources :roles
  resources :projects do
    member do
      patch :archive
      patch :unarchive
      get :activity
    end
    resources :members, only: %i[index create update destroy], controller: "projects/members"
    resources :tasks, only: %i[index new create]
    resources :epics, only: %i[index new create]
    resources :sprints, only: %i[index new create]
    resource :board, only: :show
    resource :calendar, only: :show
    resource :gantt, only: :show
    resource :report, only: :show, controller: "reports"
    resource :effort, only: :show, controller: "effort_reports"
  end
  get "effort", to: "effort_reports#show", as: :effort_report
  resources :epics, only: %i[show edit update destroy]
  resources :sprints, only: %i[show edit update destroy] do
    member do
      patch :start
      patch :complete
      post :add_tasks
      delete "tasks/:task_id", action: :remove_task, as: :remove_task
    end
  end
  resources :tasks, only: %i[show edit update destroy] do
    post :duplicate, on: :member
    patch :move, on: :member
    scope module: :tasks do
      resources :comments, only: %i[create edit update destroy], shallow: true
      resources :attachments, only: %i[create show destroy], shallow: true
      resources :uploads, only: %i[index destroy], shallow: true
      resource :qa, only: [], controller: "qa" do
        post :assign
        post :approve
        post :send_back
        post :verify
        post :estimate
        post :reopen
      end
      resources :dependencies, only: %i[create destroy], shallow: true do
        get :candidates, on: :collection
      end
      resources :subtasks, only: :create
      resources :epics, only: :create
      resources :sprints, only: :create
      resources :categories, only: :create
      resources :labels, only: :create
      resource :watch, only: %i[create destroy]
      resource :timer, only: %i[create destroy]
      resources :pull_requests, only: %i[create destroy], shallow: true
      resources :time_entries, only: %i[create destroy], shallow: true
    end
  end
  resources :notifications, only: %i[index update] do
    post :mark_all_read, on: :collection
  end
  resource :calendar, only: :show
  resource :timesheet, only: :show
  resource :report, only: :show, controller: "reports"
  get "search", to: "searches#show", as: :search
  resources :exports, only: %i[index create show destroy]
  get "fonts/search", to: "custom_fonts#search", as: :search_fonts
  get "fonts/stylesheet", to: "font_stylesheets#show", as: :font_stylesheet, defaults: { format: :css }
  resources :custom_fonts, path: "fonts", only: %i[index create destroy]
  patch "fonts/default", to: "custom_fonts#default", as: :default_font
  patch "fonts/appearance", to: "custom_fonts#appearance", as: :font_appearance
  post "markdown_preview", to: "markdown_previews#create", as: :markdown_preview
  get "my-tasks", to: "tasks#mine", as: :my_tasks
  post "my-tasks/assign", to: "tasks#bulk_assign", as: :bulk_assign_tasks
  get "task-settings", to: "task_options#index", as: :task_options
  scope "task-settings", constraints: { kind: /statuses|categories|labels/ } do
    post ":kind", to: "task_options#create", as: :task_option_kind
    patch "statuses/reorder", to: "task_options#reorder", as: :reorder_task_statuses, defaults: { kind: "statuses" }
    patch ":kind/:id", to: "task_options#update", as: :update_task_option
    delete ":kind/:id", to: "task_options#destroy", as: :destroy_task_option
  end
  resources :activity_logs, only: :index, path: "audit-log"

  resource :profile, only: %i[show edit update]
  resource :password_change, only: :update
  resource :preferences, only: %i[edit update]
end
