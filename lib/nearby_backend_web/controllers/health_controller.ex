defmodule NearbyBackendWeb.HealthController do
  use NearbyBackendWeb, :controller

  def show(conn, _params) do
    json(conn, %{
      status: "ok",
      application: "Nearby"
    })
  end
end
