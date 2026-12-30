defmodule NearbyBackendWeb.MeProfileControllerTest do
  use NearbyBackendWeb.ConnCase

  alias NearbyBackend.Accounts
  alias NearbyBackend.Guardian

  @valid_user_attrs %{
    username: "stephen_29",
    email: "stephen@example.com",
    password: "a-very-secure-password",
    date_of_birth: ~D[1997-05-10]
  }

  test "gets the authenticated user's profile", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@valid_user_attrs)
    conn = authenticated_conn(conn, user)

    conn = get(conn, "/api/me/profile")

    assert %{
             "data" => %{
               "display_name" => "stephen_29",
               "bio" => nil,
               "avatar_url" => nil
             }
           } = json_response(conn, 200)
  end

  test "updates the authenticated user's profile", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@valid_user_attrs)
    conn = authenticated_conn(conn, user)

    conn =
      put(conn, "/api/me/profile", %{
        profile: %{display_name: "Stephen", bio: "Hello Nearby!", avatar_url: nil}
      })

    assert %{
             "data" => %{
               "display_name" => "Stephen",
               "bio" => "Hello Nearby!",
               "avatar_url" => nil
             }
           } = json_response(conn, 200)
  end

  test "rejects an invalid display name", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@valid_user_attrs)
    conn = authenticated_conn(conn, user)

    conn = put(conn, "/api/me/profile", %{profile: %{display_name: ""}})

    assert conn.status == 422
    assert json_response(conn, 422)["errors"]["display_name"]
  end

  test "rejects a bio longer than 300 characters", %{conn: conn} do
    {:ok, user} = Accounts.register_user(@valid_user_attrs)
    conn = authenticated_conn(conn, user)

    conn = put(conn, "/api/me/profile", %{profile: %{bio: String.duplicate("a", 301)}})

    assert conn.status == 422
    assert json_response(conn, 422)["errors"]["bio"]
  end

  test "requires authentication to access the profile", %{conn: conn} do
    conn = get(conn, "/api/me/profile")

    assert conn.status == 401
    assert json_response(conn, 401) == %{"error" => "Unauthorized"}
  end

  test "a user's token cannot access or update another user's profile", %{conn: conn} do
    {:ok, first_user} = Accounts.register_user(@valid_user_attrs)

    second_user_attrs = %{
      username: "another_user",
      email: "another@example.com",
      password: "a-very-secure-password",
      date_of_birth: ~D[1998-06-12]
    }

    {:ok, second_user} = Accounts.register_user(second_user_attrs)
    conn = authenticated_conn(conn, first_user)

    conn = get(conn, "/api/me/profile")
    assert json_response(conn, 200)["data"]["display_name"] == "stephen_29"

    conn = authenticated_conn(Phoenix.ConnTest.build_conn(), first_user)
    conn = put(conn, "/api/me/profile", %{profile: %{display_name: "Changed by first"}})
    assert json_response(conn, 200)["data"]["display_name"] == "Changed by first"

    second_profile = Accounts.get_user_profile(second_user)
    assert second_profile.display_name == "another_user"
  end

  defp authenticated_conn(conn, user) do
    {:ok, token, _claims} = Guardian.encode_and_sign(user)
    Plug.Conn.put_req_header(conn, "authorization", "Bearer #{token}")
  end
end
