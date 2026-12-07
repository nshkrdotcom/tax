defmodule TaxWeb.Router do
  use Phoenix.Router
  import Phoenix.LiveView.Router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {TaxWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  scope "/", TaxWeb do
    pipe_through :browser
    get "/", VisualizationController, :cinema
    get "/visualizations", VisualizationController, :machines
    get "/visualizations/:machine", VisualizationController, :machines
    live "/atlas", AtlasLive, :overview
    live "/atlas/sources", AtlasLive, :sources
    live "/atlas/sources/:source_id", AtlasLive, :source
    live "/atlas/templates", AtlasLive, :templates
    live "/atlas/coverage", AtlasLive, :coverage
    live "/atlas/:subsystem", AtlasLive, :circuit
    live "/atlas/:subsystem/:node", AtlasLive, :interior
    live "/mechanisms/:id", WorkbenchLive, :show
  end
end
