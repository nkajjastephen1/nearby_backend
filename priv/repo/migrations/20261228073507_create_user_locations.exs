defmodule NearbyBackend.Repo.Migrations.CreateUserLocations do
  use Ecto.Migration

  def change do
    create table(:user_locations, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :is_discoverable, :boolean, null: false, default: false
      add :last_updated_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    execute "ALTER TABLE user_locations ADD COLUMN location geography(Point, 4326) NOT NULL",
            "ALTER TABLE user_locations DROP COLUMN location"

    create unique_index(:user_locations, [:user_id])

    execute "CREATE INDEX user_locations_location_gist_index ON user_locations USING GIST (location)"
  end
end
