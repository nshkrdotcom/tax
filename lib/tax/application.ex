defmodule Tax.Application do
  @moduledoc "Owns only long-lived runtime resources. The model and projection are pure."
  use Application

  alias Tax.Runtime.{Journal, Ledger, Observe}

  @impl true
  # tax:source application
  def start(_type, _args) do
    Observe.boot()

    children = [
      {Phoenix.PubSub, name: Tax.PubSub},
      {Registry, keys: :unique, name: Tax.Registry},
      {Journal, name: Journal},
      {Task.Supervisor, name: Tax.TaskSupervisor, max_children: 16},
      {Ledger, name: Ledger, demo: Application.get_env(:tax, :demo_tick, true)},
      Tax.Atlas.Capture
    ]

    lab = if Application.get_env(:tax, :lab_enabled, false), do: [Tax.Lab.Supervisor], else: []
    children = children ++ lab ++ [Tax.Atlas.Sampler, TaxWeb.Endpoint]

    Supervisor.start_link(children, strategy: :one_for_one, name: Tax.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    TaxWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
