defmodule NearbyBackend.Accounts do
  alias NearbyBackend.Accounts.Profile
  alias NearbyBackend.Accounts.User
  alias NearbyBackend.Accounts.UserLocation
  alias NearbyBackend.Guardian
  alias NearbyBackend.Repo

  alias Ecto.Multi
  import Ecto.Query

  def register_user(attrs) do
    user_changeset = User.registration_changeset(%User{}, attrs)

    Multi.new()
    |> Multi.insert(:user, user_changeset)
    |> Multi.insert(:profile, fn %{user: user} ->
      Ecto.build_assoc(user, :profile)
      |> Profile.changeset(%{display_name: user.username})
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{user: user}} -> {:ok, user}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def get_user_profile(%User{id: user_id}) do
    Repo.get_by(Profile, user_id: user_id)
  end

  def update_user_profile(%User{} = user, attrs) do
    case get_user_profile(user) do
      %Profile{} = profile ->
        profile
        |> Profile.changeset(attrs)
        |> Repo.update()

      nil ->
        {:error, :not_found}
    end
  end

  def get_user_location(%User{id: user_id}) do
    Repo.get_by(UserLocation, user_id: user_id)
  end

  def put_user_location(%User{} = user, attrs) do
    user_location =
      get_user_location(user) || Ecto.build_assoc(user, :location)

    user_location
    |> UserLocation.changeset(attrs)
    |> Repo.insert_or_update()
  end

  def discover_nearby(%User{} = user, radius_km) when is_number(radius_km) do
    case get_user_location(user) do
      %UserLocation{location: %Geo.Point{coordinates: {longitude, latitude}}} ->
        discover_nearby_from(user, longitude, latitude, radius_km)

      nil ->
        []
    end
  end

  def get_user(id), do: Repo.get(User, id)

  def authenticate_user(email, password) when is_binary(email) and is_binary(password) do
    normalized_email = email |> String.trim() |> String.downcase()

    case Repo.one(from user in User, where: fragment("lower(?)", user.email) == ^normalized_email) do
      %User{password_hash: password_hash} = user when is_binary(password_hash) ->
        if Argon2.verify_pass(password, password_hash) do
          with {:ok, token, claims} <- Guardian.encode_and_sign(user) do
            {:ok, user, token, claims["exp"] - claims["iat"]}
          end
        else
          {:error, :invalid_credentials}
        end

      _user ->
        {:error, :invalid_credentials}
    end
  end

  def authenticate_user(_email, _password), do: {:error, :invalid_credentials}

  defp discover_nearby_from(user, longitude, latitude, radius_km) do
    cutoff = DateTime.add(DateTime.utc_now(), -30, :minute) |> DateTime.truncate(:second)
    radius_m = radius_km * 1_000

    query =
      from location in UserLocation,
        join: discovered_user in assoc(location, :user),
        join: profile in assoc(discovered_user, :profile),
        where: location.user_id != ^user.id,
        where: location.is_discoverable == true,
        where: location.last_updated_at >= ^cutoff,
        where:
          fragment(
            "ST_DWithin(?, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography, ?)",
            location.location,
            ^longitude,
            ^latitude,
            ^radius_m
          ),
        order_by: [
          asc:
            fragment(
              "ST_Distance(?, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography)",
              location.location,
              ^longitude,
              ^latitude
            )
        ],
        select: %{
          user_id: discovered_user.id,
          username: discovered_user.username,
          display_name: profile.display_name,
          bio: profile.bio,
          avatar_url: profile.avatar_url,
          distance_m:
            fragment(
              "ST_Distance(?, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography)",
              location.location,
              ^longitude,
              ^latitude
            )
        }

    Repo.all(query)
    |> Enum.map(fn result ->
      result
      |> Map.delete(:distance_m)
      |> Map.put(:distance_km, Float.round(result.distance_m / 1_000, 1))
    end)
  end
end
