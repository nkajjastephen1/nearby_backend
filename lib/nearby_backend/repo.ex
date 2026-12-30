defmodule NearbyBackend.Repo do
  use Ecto.Repo,
    otp_app: :nearby_backend,
    adapter: Ecto.Adapters.Postgres
end
