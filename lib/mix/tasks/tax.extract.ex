defmodule Mix.Tasks.Tax.Extract do
  @moduledoc "Parses a bounded local source snapshot without loading or evaluating its code."
  @shortdoc "Extracts module-local AST facts from a trusted snapshot"
  use Mix.Task
  alias Tax.Knowledge.Extractor

  @impl true
  def run([input, output]) do
    Mix.Task.run("compile", ["--warnings-as-errors"])

    with {:ok, %{type: :regular, size: size}} when size <= 64 * 1024 * 1024 <- File.lstat(input),
         {:ok, bytes} <- File.read(input),
         {:ok, sources} when is_list(sources) and length(sources) <= 256 <- Jason.decode(bytes),
         true <- Enum.all?(sources, &valid_source?/1),
         true <- Enum.sum(Enum.map(sources, &byte_size(&1["source"]))) <= 8 * 1024 * 1024 do
      File.write!(output, Jason.encode!(Enum.map(sources, &extract/1)))
    else
      _ -> Mix.raise("Invalid bounded trusted source snapshot")
    end
  end

  def run(_), do: Mix.raise("Usage: mix tax.extract SNAPSHOT.json OUTPUT.json")

  defp valid_source?(%{"path" => path, "source" => source}),
    do:
      is_binary(path) and byte_size(path) <= 4096 and is_binary(source) and
        byte_size(source) <= 262_144

  defp valid_source?(_), do: false

  defp extract(%{"path" => path, "source" => source}) do
    case Extractor.scan(source) do
      {:ok, result} ->
        Map.put(result, :path, path)

      {:error, reason} ->
        %{path: path, modules: [], diagnostics: [%{message: "Parse failed: #{inspect(reason)}"}]}
    end
  end
end
