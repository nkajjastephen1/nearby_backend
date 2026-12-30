defmodule NearbyBackend.Accounts.UserLocation do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  import Ecto.Changeset

  schema "user_locations" do
    field :location, Geo.PostGIS.Geometry
    field :latitude, :float, virtual: true
    field :longitude, :float, virtual: true
    field :is_discoverable, :boolean, default: false
    field :last_updated_at, :utc_datetime

    belongs_to :user, NearbyBackend.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(user_location, attrs) do
    user_location
    |> cast(attrs, [:latitude, :longitude, :is_discoverable])
    |> validate_required([:latitude, :longitude])
    |> validate_number(:latitude, greater_than_or_equal_to: -90, less_than_or_equal_to: 90)
    |> validate_number(:longitude, greater_than_or_equal_to: -180, less_than_or_equal_to: 180)
    |> unique_constraint(:user_id)
    |> put_location()
  end

  defp put_location(changeset) do
    if changeset.valid? do
      latitude = get_field(changeset, :latitude)
      longitude = get_field(changeset, :longitude)

      changeset
      |> put_change(:location, %Geo.Point{
        coordinates: {longitude, latitude},
        srid: 4326
      })
      |> put_change(:last_updated_at, DateTime.utc_now() |> DateTime.truncate(:second))
      |> delete_change(:latitude)
      |> delete_change(:longitude)
    else
      changeset
    end
  end
end
