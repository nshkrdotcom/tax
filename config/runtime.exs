import Config
# Deliberately local-only; public deployment is outside the spike boundary.
if config_env() == :prod and System.get_env("PHX_SERVER") == "true" do
  config :tax, TaxWeb.Endpoint,
    server: true,
    secret_key_base: System.fetch_env!("SECRET_KEY_BASE")
end

# The laboratory is explicitly opt-in and never enabled in production.
if config_env() in [:dev, :test] do
  config :tax, :lab_enabled, System.get_env("TAX_LAB") == "1"
end
