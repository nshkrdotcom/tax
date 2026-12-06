defmodule Mix.Tasks.Tax.Match do
  @moduledoc "Ranks known machinery against trusted local Elixir source syntax."
  @shortdoc "Ranks known machinery against trusted local Elixir source syntax"
  use Mix.Task

  alias Tax.Knowledge.Extractor
  alias Tax.Knowledge.Matcher

  @impl true
  def run([path]) do
    Mix.Task.run("app.start")

    case Extractor.features(File.read!(path)) do
      {:ok, features} ->
        Mix.shell().info(
          Jason.encode!(%{features: features, candidates: Matcher.rank(features)},
            pretty: true
          )
        )

      {:error, reason} ->
        Mix.raise("Extraction failed: #{inspect(reason)}")
    end
  end

  def run(_), do: Mix.raise("Usage: mix tax.match TRUSTED_LOCAL_SOURCE.ex")
end
