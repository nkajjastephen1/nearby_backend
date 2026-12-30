defmodule NearbyBackendWeb.UserLocationControllerTest do
  use NearbyBackendWeb.ConnCase

  alias NearbyBackend.Accounts
  alias NearbyBackend.Guardian
  alias NearbyBackend.Repo

  @user_attrs %{
    username: "stephen_29",
    email: "stephen@example.com",
    password: "a-very-secure-password",
    date_of_birth: ~D[1997-05-10]
  }

  test "creates a location with discoverability disabled by default", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@user_attrs)
    conn = authenticated_conn(conn, user)

    conn = put(conn, "/api/me/location", %{location: %{latitude: 0.3476, longitude: 32.5825}})
    response = json_response(conn, 200)

    assert response["data"]["latitude"] == 0.3476
    assert response["data"]["longitude"] == 32.5825
    assert response["data"]["is_discoverable"] == false
    assert response["data"]["last_updated_at"]
  end

  test "updates the authenticated user's existing location and timestamp", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@user_attrs)

    {:ok, location} =
      Accounts.put_user_location(user, %{"latitude" => 0.3, "longitude" => 32.5})

    old_timestamp = DateTime.add(location.last_updated_at, -60, :minute)
    location = Repo.update!(Ecto.Changeset.change(location, last_updated_at: old_timestamp))
    conn = authenticated_conn(conn, user)

    conn =
      put(conn, "/api/me/location", %{
        location: %{latitude: 0.3476, longitude: 32.5825},
        is_discoverable: true
      })

    response = json_response(conn, 200)
    assert response["data"]["is_discoverable"]

    assert {:ok, new_timestamp, _offset} =
             DateTime.from_iso8601(response["data"]["last_updated_at"])

    assert DateTime.compare(new_timestamp, old_timestamp) == :gt
    assert response["data"]["latitude"] == 0.3476
    assert location.user_id == user.id
  end

  test "rejects invalid latitude, longitude, and discoverability values", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@user_attrs)
    conn = authenticated_conn(conn, user)

    bad_latitude = put(conn, "/api/me/location", %{location: %{latitude: 91, longitude: 32}})
    assert json_response(bad_latitude, 422)["errors"]["latitude"]

    bad_longitude = put(conn, "/api/me/location", %{location: %{latitude: 0, longitude: 181}})
    assert json_response(bad_longitude, 422)["errors"]["longitude"]

    bad_discoverability =
      put(conn, "/api/me/location", %{
        location: %{latitude: 0, longitude: 32},
        is_discoverable: "sometimes"
      })

    assert json_response(bad_discoverability, 422)["errors"]["is_discoverable"]
  end

  test "allows discoverability to be enabled and disabled", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@user_attrs)
    conn = authenticated_conn(conn, user)

    enabled =
      put(conn, "/api/me/location", %{
        location: %{latitude: 0.3, longitude: 32.5},
        is_discoverable: true
      })

    assert json_response(enabled, 200)["data"]["is_discoverable"]

    conn = authenticated_conn(Phoenix.ConnTest.build_conn(), user)

    disabled =
      put(conn, "/api/me/location", %{
        location: %{latitude: 0.3, longitude: 32.5},
        is_discoverable: false
      })

    refute json_response(disabled, 200)["data"]["is_discoverable"]
  end

  test "returns the authenticated user's own location or 404 when absent", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@user_attrs)
    conn = authenticated_conn(conn, user)

    assert json_response(get(conn, "/api/me/location"), 404)["error"] == "Location not found"

    conn = authenticated_conn(Phoenix.ConnTest.build_conn(), user)
    put(conn, "/api/me/location", %{location: %{latitude: 0.3, longitude: 32.5}})
    conn = authenticated_conn(Phoenix.ConnTest.build_conn(), user)

    assert json_response(get(conn, "/api/me/location"), 200)["data"]["longitude"] == 32.5
  end

  test "does not allow a request body to target another user's location", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@user_attrs)

    other_attrs = %{
      username: "another_user",
      email: "another@example.com",
      password: "a-very-secure-password",
      date_of_birth: ~D[1998-06-12]
    }

    {:ok, other_user} = Accounts.register_user(other_attrs)
    conn = authenticated_conn(conn, user)

    conn =
      put(conn, "/api/me/location", %{
        user_id: other_user.id,
        location: %{latitude: 0.3, longitude: 32.5}
      })

    assert json_response(conn, 200)["data"]["longitude"] == 32.5
    assert Accounts.get_user_location(user)
    assert Accounts.get_user_location(other_user) == nil
  end

  test "location endpoints require authentication", %{conn: conn} do
    assert json_response(get(conn, "/api/me/location"), 401)["error"] == "Unauthorized"

    conn = Phoenix.ConnTest.build_conn()
    response = put(conn, "/api/me/location", %{location: %{latitude: 0, longitude: 32}})
    assert json_response(response, 401)["error"] == "Unauthorized"
  end

  defp authenticated_conn(conn, user) do
    {:ok, token, _claims} = Guardian.encode_and_sign(user)
    Plug.Conn.put_req_header(conn, "authorization", "Bearer #{token}")
  end
end
