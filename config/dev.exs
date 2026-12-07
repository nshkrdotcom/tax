import Config

config :tax, TaxWeb.Endpoint,
  secret_key_base: String.duplicate("tax-dev-local-only-", 5),
  watchers: [esbuild: {Esbuild, :install_and_run, [:tax, ~w(--sourcemap=inline --watch)]}]

config :tax, :lab_enabled, true

config :logger, :level, :info
