import Config

config :tax, TaxWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [formats: [html: TaxWeb.ErrorHTML], layout: false],
  pubsub_server: Tax.PubSub,
  live_view: [signing_salt: "tax-local-v1"],
  http: [ip: {127, 0, 0, 1}, port: 4000],
  check_origin: ["//localhost:4000", "//127.0.0.1:4000"]

config :phoenix, :json_library, Jason

config :esbuild,
  version: "0.25.12",
  tax: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets --external:/assets/*),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

import_config "#{config_env()}.exs"
