defmodule Mix.Tasks.Tax.Match do
  @shortdoc "Ranks known machinery against trusted local Elixir source syntax"
  use Mix.Task
  @impl true
  def run([path]) do
    Mix.Task.run("app.start")

    case Tax.Knowledge.Extractor.features(File.read!(path)) do
      {:ok, features} ->
        Mix.shell().info(
          Jason.encode!(%{features: features, candidates: Tax.Knowledge.Matcher.rank(features)},
            pretty: true
          )
        )

      {:error, reason} ->
        Mix.raise("Extraction failed: #{inspect(reason)}")
    end
  end

  def run(_), do: Mix.raise("Usage: mix tax.match TRUSTED_LOCAL_SOURCE.ex")
end
