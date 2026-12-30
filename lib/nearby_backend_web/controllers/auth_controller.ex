defmodule NearbyBackendWeb.AuthController do
  use NearbyBackendWeb, :controller

  alias NearbyBackend.Accounts

  def register(conn, %{"user" => user_params}) do
    case Accounts.register_user(user_params) do
      {:ok, user} ->
        conn
        |> put_status(:created)
        |> json(%{
          data: %{
            id: user.id,
            username: user.username,
            email: user.email,
            date_of_birth: user.date_of_birth
          }
        })

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          errors: translate_errors(changeset)
        })
    end
  end

  def register(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Invalid registration request"})
  end

  def login(conn, %{"user" => %{"email" => email, "password" => password}})
      when is_binary(email) and is_binary(password) and email != "" and password != "" do
    case Accounts.authenticate_user(email, password) do
      {:ok, user, token, expires_in} ->
        json(conn, %{
          data: %{
            token: token,
            token_type: "Bearer",
            expires_in: expires_in,
            user: %{
              id: user.id,
              username: user.username,
              email: user.email,
              date_of_birth: user.date_of_birth
            }
          }
        })

      {:error, :invalid_credentials} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "Invalid email or password"})
    end
  end

  def login(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Invalid login request"})
  end

  defp translate_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, _opts} ->
      message
    end)
  end
end
