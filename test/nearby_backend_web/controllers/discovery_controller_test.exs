defmodule NearbyBackendWeb.DiscoveryControllerTest do
  use NearbyBackendWeb.ConnCase

  alias NearbyBackend.Accounts
  alias NearbyBackend.Guardian
  alias NearbyBackend.Repo

  test "returns fresh discoverable users in the default radius, nearest first, without private data",
       %{
         conn: conn
       } do
    owner = create_user("owner")
    near = create_user("near")
    farther = create_user("farther")
    outside = create_user("outside")
    private = create_user("private")
    stale = create_user("stale")
    create_user("no_location")

    set_location(owner, 32.5825, 0.3476, false)
    set_location(near, 32.5925, 0.3476, true)
    set_location(farther, 32.6325, 0.3476, true)
    set_location(outside, 32.7225, 0.3476, true)
    set_location(private, 32.5835, 0.3476, false)
    set_location(stale, 32.5845, 0.3476, true)

    stale_location = Accounts.get_user_location(stale)
    stale_time = DateTime.add(DateTime.utc_now(), -31, :minute) |> DateTime.truncate(:second)
    Repo.update!(Ecto.Changeset.change(stale_location, last_updated_at: stale_time))

    conn = authenticated_conn(conn, owner)
    response = conn |> get("/api/discovery/nearby") |> json_response(200)
    results = response["data"]

    assert Enum.map(results, & &1["user_id"]) == [near.id, farther.id],
           inspect(%{outside: outside.id, stale: stale.id, actual: results})

    assert Enum.at(results, 0)["distance_km"] < Enum.at(results, 1)["distance_km"]

    result = hd(results)
    assert result["username"] == near.username
    assert result["display_name"] == near.username
    refute Map.has_key?(result, "latitude")
    refute Map.has_key?(result, "longitude")
    refute Map.has_key?(result, "location")
    refute Map.has_key?(result, "email")
    refute Map.has_key?(result, "date_of_birth")
    refute Map.has_key?(result, "password_hash")
  end

  test "respects a custom radius", %{conn: conn} do
    owner = create_user("radius_owner")
    near = create_user("radius_near")
    farther = create_user("radius_farther")

    set_location(owner, 32.5825, 0.3476, false)
    set_location(near, 32.5925, 0.3476, true)
    set_location(farther, 32.6325, 0.3476, true)

    conn = authenticated_conn(conn, owner)
    response = conn |> get("/api/discovery/nearby?radius=2") |> json_response(200)

    assert Enum.map(response["data"], & &1["user_id"]) == [near.id]
  end

  test "rejects radius values outside the supported range", %{conn: conn} do
    owner = create_user("invalid_radius")
    set_location(owner, 32.5825, 0.3476, false)
    conn = authenticated_conn(conn, owner)

    for radius <- ["0.5", "51", "invalid"] do
      response = get(conn, "/api/discovery/nearby?radius=#{radius}")
      assert json_response(response, 422)["error"] == "Radius must be between 1 and 50 km"
    end
  end

  test "returns an empty list when the authenticated user has no location", %{conn: conn} do
    owner = create_user("unlocated_owner")
    conn = authenticated_conn(conn, owner)

    assert json_response(get(conn, "/api/discovery/nearby"), 200)["data"] == []
  end

  test "discovery requires authentication", %{conn: conn} do
    response = get(conn, "/api/discovery/nearby")

    assert response.status == 401
    assert json_response(response, 401)["error"] == "Unauthorized"
  end

  defp create_user(suffix) do
    attrs = %{
      username: "user_#{suffix}",
      email: "#{suffix}@example.com",
      password: "a-very-secure-password",
      date_of_birth: ~D[1997-05-10]
    }

    {:ok, user} = Accounts.register_user(attrs)
    user
  end

  defp set_location(user, longitude, latitude, is_discoverable) do
    {:ok, location} =
      Accounts.put_user_location(user, %{
        "longitude" => longitude,
        "latitude" => latitude,
        "is_discoverable" => is_discoverable
      })

    location
  end

  defp authenticated_conn(conn, user) do
    {:ok, token, _claims} = Guardian.encode_and_sign(user)
    Plug.Conn.put_req_header(conn, "authorization", "Bearer #{token}")
  end
end
