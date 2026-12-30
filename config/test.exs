import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :nearby_backend, NearbyBackend.Repo,
  username: "postgres",
  password: "723211",
  hostname: "localhost",
  port: 5433,
  database: "nearby_backend_test#{System.get_env("MIX_TEST_PARTITION")}",
  types: NearbyBackend.PostgresTypes,
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :nearby_backend, NearbyBackendWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "OUQQu9Uy2niTR+hVYeNoClpKpJvtmZsDKO3lQncePJ+BCULWSAvV9xyOm4dtORdT",
  server: false

# In test we don't send emails
config :nearby_backend, NearbyBackend.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
