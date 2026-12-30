defmodule NearbyBackend.Messaging.Message do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  import Ecto.Changeset

  schema "messages" do
    field :content, :string
    field :client_message_id, :binary_id

    belongs_to :conversation, NearbyBackend.Messaging.Conversation
    belongs_to :sender, NearbyBackend.Accounts.User

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(message, attrs) do
    message
    |> cast(attrs, [:content, :client_message_id])
    |> update_change(:content, &String.trim/1)
    |> validate_required([:content, :client_message_id])
    |> validate_length(:content, max: 5_000)
    |> unique_constraint(:client_message_id, name: :messages_client_request_index)
    |> foreign_key_constraint(:conversation_id)
    |> foreign_key_constraint(:sender_id)
  end
end
