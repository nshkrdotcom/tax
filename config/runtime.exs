import Config
# Deliberately local-only; public deployment is outside the spike boundary.
if config_env() == :prod and System.get_env("PHX_SERVER") == "true" do
  config :tax, TaxWeb.Endpoint,
    server: true,
    secret_key_base: System.fetch_env!("SECRET_KEY_BASE")
end
