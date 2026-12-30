defmodule NearbyBackendWeb.Router do
  use NearbyBackendWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", NearbyBackendWeb do
    pipe_through :api

    get "/health", HealthController, :show
    post "/auth/register", AuthController, :register
    post "/auth/login", AuthController, :login
  end

  pipeline :authenticated_api do
    plug NearbyBackendWeb.AuthPipeline
  end

  scope "/api", NearbyBackendWeb do
    pipe_through [:api, :authenticated_api]

    get "/me", MeController, :show
    get "/me/profile", MeController, :show_profile
    put "/me/profile", MeController, :update_profile
    get "/me/location", UserLocationController, :show
    put "/me/location", UserLocationController, :upsert
    get "/discovery/nearby", DiscoveryController, :nearby
    post "/conversations", ConversationController, :create
    get "/conversations", ConversationController, :index
    get "/conversations/:id", ConversationController, :show
    get "/conversations/:conversation_id/messages", MessageController, :index
    post "/conversations/:conversation_id/messages", MessageController, :create
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:nearby_backend, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through [:fetch_session, :protect_from_forgery]

      live_dashboard "/dashboard", metrics: NearbyBackendWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
