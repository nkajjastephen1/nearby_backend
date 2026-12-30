defmodule NearbyBackend.Repo.Migrations.CreateConversationsAndMessages do
  use Ecto.Migration

  def change do
    create table(:conversations, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_one_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :user_two_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:conversations, [:user_one_id, :user_two_id],
             name: :conversations_participant_pair_index
           )

    create index(:conversations, [:user_one_id, :updated_at])
    create index(:conversations, [:user_two_id, :updated_at])

    create constraint(:conversations, :conversations_ordered_participants,
             check: "user_one_id < user_two_id"
           )

    create table(:messages, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :conversation_id,
          references(:conversations, type: :binary_id, on_delete: :delete_all),
          null: false

      add :sender_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :content, :text, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create index(:messages, [:conversation_id, :inserted_at, :id])
    create index(:messages, [:sender_id])
  end
end
