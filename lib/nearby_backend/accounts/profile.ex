defmodule NearbyBackend.Accounts.Profile do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  import Ecto.Changeset

  schema "profiles" do
    field :display_name, :string
    field :bio, :string
    field :avatar_url, :string

    belongs_to :user, NearbyBackend.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(profile, attrs) do
    profile
    |> cast(attrs, [:display_name, :bio, :avatar_url])
    |> validate_required([:display_name])
    |> validate_length(:display_name, max: 50)
    |> validate_length(:bio, max: 300)
  end
end
