defmodule Mix.Tasks.Tax.Check do
  @moduledoc "Explores a finite curated command alphabet against executable model laws."
  @shortdoc "Explores a finite curated command alphabet against executable model laws"
  use Mix.Task

  alias Tax.Core.Explorer
  alias Tax.Knowledge.Catalog

  @impl true
  def run([id | rest]) do
    Mix.Task.run("app.start")
    card = Catalog.get(id) || Mix.raise("Unknown mechanism")

    depth =
      case rest do
        [] ->
          4

        [text] ->
          case Integer.parse(text) do
            {n, ""} when n >= 0 and n <= 6 -> n
            _ -> Mix.raise("Depth must be 0..6")
          end

        _ ->
          Mix.raise("Usage: mix tax.check ID [DEPTH]")
      end

    result = Explorer.check(card, depth, 2_000)
    Mix.shell().info(Jason.encode!(result, pretty: true))
    if result.status == "counterexample", do: Mix.raise("Counterexample found")
  end

  def run(_), do: Mix.raise("Usage: mix tax.check ID [DEPTH]")
end
