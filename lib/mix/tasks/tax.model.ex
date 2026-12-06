defmodule Mix.Tasks.Tax.Model do
  @moduledoc "Exports deterministic scenario frames as JSON."
  @shortdoc "Exports deterministic scenario frames as JSON"
  use Mix.Task

  alias Tax.Core.Model
  alias Tax.Knowledge.Catalog

  @impl true
  def run([id]) do
    Mix.Task.run("app.start")
    card = Catalog.get(id) || Mix.raise("Unknown mechanism")

    Mix.shell().info(Jason.encode!(Model.frames(card, hd(card["scenarios"])), pretty: true))
  end

  def run(_), do: Mix.raise("Usage: mix tax.model ID")
end
