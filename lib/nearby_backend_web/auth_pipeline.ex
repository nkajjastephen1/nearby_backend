defmodule NearbyBackendWeb.AuthPipeline do
  use Guardian.Plug.Pipeline,
    otp_app: :nearby_backend,
    module: NearbyBackend.Guardian,
    error_handler: NearbyBackendWeb.AuthErrorHandler

  plug Guardian.Plug.VerifyHeader, scheme: "Bearer"
  plug Guardian.Plug.EnsureAuthenticated
  plug Guardian.Plug.LoadResource
end
