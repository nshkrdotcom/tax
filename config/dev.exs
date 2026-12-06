import Config

config :tax, TaxWeb.Endpoint,
  server: true,
  secret_key_base: String.duplicate("tax-dev-local-only-", 5),
  watchers: [esbuild: {Esbuild, :install_and_run, [:tax, ~w(--sourcemap=inline --watch)]}]

config :logger, :level, :info
