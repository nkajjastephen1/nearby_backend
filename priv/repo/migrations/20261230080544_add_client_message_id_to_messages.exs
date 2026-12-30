defmodule NearbyBackend.Repo.Migrations.AddClientMessageIdToMessages do
  use Ecto.Migration

  def change do
    alter table(:messages) do
      add :client_message_id, :binary_id
    end

    execute "UPDATE messages SET client_message_id = gen_random_uuid() WHERE client_message_id IS NULL"

    alter table(:messages) do
      modify :client_message_id, :binary_id, null: false
    end

    create unique_index(:messages, [:conversation_id, :sender_id, :client_message_id],
             name: :messages_client_request_index
           )
  end
end
