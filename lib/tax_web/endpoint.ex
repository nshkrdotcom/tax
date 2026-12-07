defmodule TaxWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :tax

  @session_options [
    store: :cookie,
    key: "_tax_key",
    signing_salt: "tax-local-session",
    same_site: "Lax"
  ]
  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]
  plug Plug.Static, at: "/", from: :tax, gzip: false, only: ~w(assets visualization-assets)
  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library(),
    length: 128_000

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug TaxWeb.Router
end
