defmodule Mix.Tasks.Tax.Run do
  @moduledoc "Runs an allowlisted real fixture and prints observations."
  @shortdoc "Runs an allowlisted real fixture and prints observations"
  use Mix.Task

  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.Experiments
  alias Tax.Runtime.Journal
  alias Tax.Runtime.Observe

  @impl true
  def run([id | rest]) do
    Mix.Task.run("app.start")
    card = Catalog.get(id) || Mix.raise("Unknown mechanism")
    if not Experiments.runnable?(id), do: Mix.raise("No runtime adapter")

    scenario =
      case rest do
        [] ->
          hd(card["scenarios"])

        [name] ->
          Enum.find(card["scenarios"], &(&1["id"] == name)) || Mix.raise("Unknown scenario")

        _ ->
          Mix.raise("Usage: mix tax.run ID [SCENARIO]")
      end

    run = Observe.run_id()
    result = Experiments.execute(id, run, scenario["actions"])

    Mix.shell().info(
      Jason.encode!(%{result: inspect(result), observation: Journal.read(id, run)},
        pretty: true
      )
    )
  end

  def run(_), do: Mix.raise("Usage: mix tax.run ID [SCENARIO]")
end
