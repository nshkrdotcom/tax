defmodule Tax.Lab.Supervisor do
  @moduledoc "Optional isolated laboratory. Controller restart destroys the old run tree."
  use Supervisor
  def start_link(_), do: Supervisor.start_link(__MODULE__, nil, name: __MODULE__)
  @impl true
  def init(_) do
    Supervisor.init(
      [Tax.Lab.Controller, {DynamicSupervisor, name: Tax.Lab.Runs, strategy: :one_for_one}],
      strategy: :rest_for_one
    )
  end
end

defmodule Tax.Lab.RunSupervisor do
  @moduledoc "One explicitly reset run; never silently restarted."
  use Supervisor
  def start_link(config), do: Supervisor.start_link(__MODULE__, config, name: __MODULE__)

  def child_spec(run),
    do: %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [run]},
      restart: :temporary,
      type: :supervisor
    }

  @impl true
  def init({run, _profile, _path} = config) do
    Supervisor.init(
      [
        {Tax.Lab.Pool, run},
        {Tax.Lab.Store, config},
        {Tax.Lab.Channel, run},
        {Tax.Lab.Worker, {run, "a"}},
        {Tax.Lab.Worker, {run, "b"}}
      ],
      strategy: :one_for_one,
      max_restarts: 4,
      max_seconds: 10
    )
  end
end
