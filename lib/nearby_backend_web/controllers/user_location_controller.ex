defmodule NearbyBackendWeb.UserLocationController do
  use NearbyBackendWeb, :controller

  alias NearbyBackend.Accounts
  alias NearbyBackend.Accounts.UserLocation

  def show(conn, _params) do
    user = NearbyBackend.Guardian.Plug.current_resource(conn)

    case Accounts.get_user_location(user) do
      %UserLocation{} = location ->
        json(conn, %{data: location_data(location)})

      nil ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Location not found"})
    end
  end

  def upsert(conn, %{"location" => attrs} = params) when is_map(attrs) do
    user = NearbyBackend.Guardian.Plug.current_resource(conn)
    attrs = Map.merge(attrs, Map.take(params, ["is_discoverable"]))

    case Accounts.put_user_location(user, attrs) do
      {:ok, location} ->
        json(conn, %{data: location_data(location)})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: translate_errors(changeset)})
    end
  end

  def upsert(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Invalid location request"})
  end

  defp location_data(location) do
    %Geo.Point{coordinates: {longitude, latitude}} = location.location

    %{
      latitude: latitude,
      longitude: longitude,
      is_discoverable: location.is_discoverable,
      last_updated_at: location.last_updated_at
    }
  end

  defp translate_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, _opts} ->
      message
    end)
  end
end
