defmodule Mix.Tasks.Tax.Match do
  @moduledoc "Ranks known machinery against trusted local Elixir source syntax, by module."
  @shortdoc "Ranks known machinery against trusted local Elixir source syntax"
  use Mix.Task
  alias Tax.Knowledge.Extractor

  @impl true
  def run([path]) do
    Mix.Task.run("compile", ["--warnings-as-errors"])

    with {:ok, %{type: :regular, size: size}} when size <= 262_144 <- File.lstat(path),
         {:ok, source} <- File.read(path),
         {:ok, result} <- Extractor.scan(source) do
      Mix.shell().info(Jason.encode!(result, pretty: true))
    else
      {:error, reason} -> Mix.raise("Extraction failed: #{inspect(reason)}")
      _ -> Mix.raise("Expected a bounded regular trusted local source file")
    end
  end

  def run(_), do: Mix.raise("Usage: mix tax.match TRUSTED_LOCAL_SOURCE.ex")
end
