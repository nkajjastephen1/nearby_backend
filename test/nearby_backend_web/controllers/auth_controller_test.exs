defmodule NearbyBackendWeb.AuthControllerTest do
  use NearbyBackendWeb.ConnCase

  describe "POST /api/auth/register" do
    @valid_params %{
      user: %{
        username: "stephen_29",
        email: "stephen@example.com",
        password: "a-very-secure-password",
        date_of_birth: "1997-05-10"
      }
    }

    test "registers a user with valid details", %{conn: conn} do
      conn = post(conn, "/api/auth/register", @valid_params)

      assert conn.status == 201

      response = json_response(conn, 201)

      assert response["data"]["username"] == "stephen_29"
      assert response["data"]["email"] == "stephen@example.com"
      assert response["data"]["id"]

      refute Map.has_key?(response["data"], "password")
      refute Map.has_key?(response["data"], "password_hash")
    end

    test "rejects invalid registration details", %{conn: conn} do
      params = put_in(@valid_params, [:user, :password], "short")

      conn = post(conn, "/api/auth/register", params)

      assert conn.status == 422
      assert json_response(conn, 422)["errors"]["password"]
    end

    test "rejects requests without user parameters", %{conn: conn} do
      conn = post(conn, "/api/auth/register", %{})

      assert conn.status == 400
      assert json_response(conn, 400)["error"] == "Invalid registration request"
    end
  end

  describe "POST /api/auth/login" do
    @valid_params %{
      user: %{
        username: "stephen_29",
        email: "stephen@example.com",
        password: "a-very-secure-password",
        date_of_birth: "1997-05-10"
      }
    }

    test "authenticates with normalized email and returns a bearer token", %{conn: conn} do
      {:ok, _user} = NearbyBackend.Accounts.register_user(@valid_params.user)

      conn =
        post(conn, "/api/auth/login", %{
          user: %{email: "  STEPHEN@EXAMPLE.COM ", password: "a-very-secure-password"}
        })

      assert conn.status == 200
      response = json_response(conn, 200)
      assert response["data"]["token"]
      assert response["data"]["token_type"] == "Bearer"
      assert response["data"]["expires_in"] == 3600
      assert response["data"]["user"]["email"] == "stephen@example.com"
      refute Map.has_key?(response["data"]["user"], "password")
      refute Map.has_key?(response["data"]["user"], "password_hash")
    end

    test "returns the same error for unknown emails and incorrect passwords", %{conn: conn} do
      {:ok, _user} = NearbyBackend.Accounts.register_user(@valid_params.user)

      wrong_password =
        post(conn, "/api/auth/login", %{
          user: %{email: "stephen@example.com", password: "incorrect-password"}
        })

      unknown_email =
        post(conn, "/api/auth/login", %{
          user: %{email: "unknown@example.com", password: "a-very-secure-password"}
        })

      assert json_response(wrong_password, 401) == %{"error" => "Invalid email or password"}
      assert json_response(unknown_email, 401) == %{"error" => "Invalid email or password"}
    end

    test "rejects malformed login requests", %{conn: conn} do
      conn = post(conn, "/api/auth/login", %{"user" => %{"email" => "stephen@example.com"}})

      assert conn.status == 400
      assert json_response(conn, 400)["error"] == "Invalid login request"
    end
  end
end
