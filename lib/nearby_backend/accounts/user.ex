defmodule NearbyBackend.Accounts.User do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  import Ecto.Changeset

  schema "users" do
    field :username, :string
    field :email, :string
    field :password_hash, :string
    field :password, :string, virtual: true
    field :date_of_birth, :date
    field :email_verified_at, :utc_datetime

    has_one :profile, NearbyBackend.Accounts.Profile
    has_one :location, NearbyBackend.Accounts.UserLocation

    has_many :conversations_as_user_one, NearbyBackend.Messaging.Conversation,
      foreign_key: :user_one_id

    has_many :conversations_as_user_two, NearbyBackend.Messaging.Conversation,
      foreign_key: :user_two_id

    has_many :sent_messages, NearbyBackend.Messaging.Message, foreign_key: :sender_id

    timestamps(type: :utc_datetime)
  end

  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, [:username, :email, :password, :date_of_birth])
    |> update_change(:username, &String.downcase(String.trim(&1)))
    |> update_change(:email, &String.downcase(String.trim(&1)))
    |> validate_required([:username, :email, :password, :date_of_birth])
    |> validate_length(:username, min: 3, max: 30)
    |> validate_format(:username, ~r/\A[a-z0-9_]+\z/)
    |> validate_format(:email, ~r/^[^\s]+@[^\s]+\.[^\s]+$/)
    |> validate_length(:password, min: 12, max: 128)
    |> hash_password()
    |> unique_constraint(:username, name: :users_username_lower_index)
    |> unique_constraint(:email, name: :users_email_lower_index)
  end

  defp hash_password(changeset) do
    if changeset.valid? do
      password = get_change(changeset, :password)

      changeset
      |> put_change(:password_hash, Argon2.hash_pwd_salt(password))
      |> delete_change(:password)
    else
      changeset
    end
  end
end
