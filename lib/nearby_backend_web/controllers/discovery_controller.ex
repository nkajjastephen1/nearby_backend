defmodule NearbyBackendWeb.DiscoveryController do
  use NearbyBackendWeb, :controller

  alias NearbyBackend.Accounts

  def nearby(conn, params) do
    case parse_radius(params["radius"]) do
      {:ok, radius_km} ->
        user = NearbyBackend.Guardian.Plug.current_resource(conn)
        json(conn, %{data: Accounts.discover_nearby(user, radius_km)})

      :error ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "Radius must be between 1 and 50 km"})
    end
  end

  defp parse_radius(nil), do: {:ok, 10.0}

  defp parse_radius(value) when is_binary(value) do
    case Float.parse(value) do
      {radius, ""} when radius >= 1 and radius <= 50 -> {:ok, radius}
      _ -> :error
    end
  end

  defp parse_radius(_value), do: :error
end
