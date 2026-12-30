defmodule NearbyBackend.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :username, :string, null: false
      add :email, :string, null: false
      add :password_hash, :string, null: false
      add :date_of_birth, :date, null: false
      add :email_verified_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, ["lower(username)"], name: :users_username_lower_index)

    create unique_index(:users, ["lower(email)"], name: :users_email_lower_index)
  end
end
