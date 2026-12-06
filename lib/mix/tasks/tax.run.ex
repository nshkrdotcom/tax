defmodule Mix.Tasks.Tax.Run do
  @shortdoc "Runs an allowlisted real fixture and prints observations"
  use Mix.Task
  @impl true
  def run([id | rest]) do
    Mix.Task.run("app.start")
    card = Tax.Knowledge.Catalog.get(id) || Mix.raise("Unknown mechanism")
    if not Tax.Runtime.Experiments.runnable?(id), do: Mix.raise("No runtime adapter")

    scenario =
      case rest do
        [] ->
          hd(card["scenarios"])

        [name] ->
          Enum.find(card["scenarios"], &(&1["id"] == name)) || Mix.raise("Unknown scenario")

        _ ->
          Mix.raise("Usage: mix tax.run ID [SCENARIO]")
      end

    run = Tax.Runtime.Observe.run_id()
    result = Tax.Runtime.Experiments.execute(id, run, scenario["actions"])

    Mix.shell().info(
      Jason.encode!(%{result: inspect(result), observation: Tax.Runtime.Journal.read(id, run)},
        pretty: true
      )
    )
  end

  def run(_), do: Mix.raise("Usage: mix tax.run ID [SCENARIO]")
end
