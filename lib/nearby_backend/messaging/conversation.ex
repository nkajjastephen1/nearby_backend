defmodule NearbyBackend.Messaging.Conversation do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  import Ecto.Changeset

  schema "conversations" do
    belongs_to :user_one, NearbyBackend.Accounts.User
    belongs_to :user_two, NearbyBackend.Accounts.User
    has_many :messages, NearbyBackend.Messaging.Message

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(conversation, attrs) do
    conversation
    |> cast(attrs, [:user_one_id, :user_two_id])
    |> validate_required([:user_one_id, :user_two_id])
    |> validate_ordered_participants()
    |> unique_constraint(:user_one_id, name: :conversations_participant_pair_index)
    |> check_constraint(:user_one_id, name: :conversations_ordered_participants)
    |> foreign_key_constraint(:user_one_id)
    |> foreign_key_constraint(:user_two_id)
  end

  def activity_changeset(conversation, updated_at) do
    change(conversation, updated_at: updated_at)
  end

  defp validate_ordered_participants(changeset) do
    user_one_id = get_field(changeset, :user_one_id)
    user_two_id = get_field(changeset, :user_two_id)

    if is_binary(user_one_id) and is_binary(user_two_id) and user_one_id >= user_two_id do
      add_error(
        changeset,
        :user_two_id,
        "must be different from user_one_id and ordered after it"
      )
    else
      changeset
    end
  end
end
