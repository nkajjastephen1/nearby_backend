defmodule NearbyBackendWeb.MeController do
  use NearbyBackendWeb, :controller

  alias NearbyBackend.Accounts

  def show(conn, _params) do
    user = NearbyBackend.Guardian.Plug.current_resource(conn)

    json(conn, %{
      data: %{
        id: user.id,
        username: user.username,
        email: user.email,
        date_of_birth: user.date_of_birth,
        email_verified_at: user.email_verified_at
      }
    })
  end

  def show_profile(conn, _params) do
    user = NearbyBackend.Guardian.Plug.current_resource(conn)

    case Accounts.get_user_profile(user) do
      nil ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Profile not found"})

      profile ->
        json(conn, %{data: profile_data(profile)})
    end
  end

  def update_profile(conn, %{"profile" => attrs}) when is_map(attrs) do
    user = NearbyBackend.Guardian.Plug.current_resource(conn)

    case Accounts.update_user_profile(user, attrs) do
      {:ok, profile} ->
        json(conn, %{data: profile_data(profile)})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: translate_errors(changeset)})

      {:error, :not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Profile not found"})
    end
  end

  def update_profile(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Invalid profile request"})
  end

  defp profile_data(profile) do
    %{
      id: profile.id,
      display_name: profile.display_name,
      bio: profile.bio,
      avatar_url: profile.avatar_url
    }
  end

  defp translate_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, _opts} ->
      message
    end)
  end
end
