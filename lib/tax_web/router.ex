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
    live "/", WorkbenchLive, :index
    live "/mechanisms/:id", WorkbenchLive, :show
  end
end
