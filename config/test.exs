import Config

config :tax, TaxWeb.Endpoint,
  server: false,
  secret_key_base: String.duplicate("tax-test-local-only-", 5)

config :logger, :level, :warning

config :tax, :demo_tick, false

# Fixed local owner acknowledgement-loss regression seam, never enabled in dev/prod.
config :tax, :lab_test_faults, true
