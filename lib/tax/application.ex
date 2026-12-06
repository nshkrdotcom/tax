defmodule Tax.Application do
  @moduledoc "Owns only long-lived runtime resources. The model and projection are pure."
  use Application

  @impl true
  # tax:source application
  def start(_type, _args) do
    Tax.Runtime.Observe.boot()

    children = [
      {Phoenix.PubSub, name: Tax.PubSub},
      {Registry, keys: :unique, name: Tax.Registry},
      {Tax.Runtime.Journal, name: Tax.Runtime.Journal},
      {Task.Supervisor, name: Tax.TaskSupervisor, max_children: 16},
      {Tax.Runtime.Ledger,
       name: Tax.Runtime.Ledger, demo: Application.get_env(:tax, :demo_tick, true)},
      TaxWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: Tax.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    TaxWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
