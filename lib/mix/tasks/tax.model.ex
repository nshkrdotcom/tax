defmodule Mix.Tasks.Tax.Model do
  @shortdoc "Exports deterministic scenario frames as JSON"
  use Mix.Task
  @impl true
  def run([id]) do
    Mix.Task.run("app.start")
    card = Tax.Knowledge.Catalog.get(id) || Mix.raise("Unknown mechanism")

    Mix.shell().info(
      Jason.encode!(Tax.Core.Model.frames(card, hd(card["scenarios"])), pretty: true)
    )
  end

  def run(_), do: Mix.raise("Usage: mix tax.model ID")
end
