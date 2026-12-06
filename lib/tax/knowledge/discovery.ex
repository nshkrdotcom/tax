defmodule Tax.Knowledge.Discovery do
  @moduledoc "Read-only compiled source index and explicit session-local review decisions."
  alias Tax.Knowledge.Catalog

  @path Path.expand("../../../priv/catalog/discovery.json", __DIR__)
  @external_resource @path
  @snapshot @path |> File.read!() |> Jason.decode!()
  @revision @snapshot["revision"]
  @files Map.new(@snapshot["files"], &{&1["id"], &1})
  @symbols Map.new(@snapshot["symbols"], &{&1["id"], &1})
  @facts Map.new(@snapshot["facts"], &{&1["id"], &1})
  @candidates Map.new(@snapshot["candidates"], &{&1["id"], &1})

  def view(reviews) do
    %{
      revision: @revision,
      parser: @snapshot["parser"] || "lexical-v1",
      catalog_revision: @snapshot["catalog_revision"],
      stale: @snapshot["catalog_revision"] != Catalog.revision(),
      candidates: Enum.map(@snapshot["candidates"], &expand(&1, reviews)),
      diagnostics: @snapshot["diagnostics"]
    }
  end

  def review(reviews, %{
        "id" => id,
        "revision" => revision,
        "decision" => decision,
        "note" => note
      })
      when revision == @revision and decision in ["accepted", "refined", "rejected"] and
             is_binary(note) and byte_size(note) <= 512 do
    cond do
      @snapshot["catalog_revision"] != Catalog.revision() ->
        {:error, "Index revision is stale"}

      not Map.has_key?(@candidates, id) ->
        {:error, "Unknown candidate"}

      decision == "refined" and String.trim(note) == "" ->
        {:error, "Refinement requires a note"}

      true ->
        {:ok, Map.put(reviews, id, %{revision: revision, decision: decision, note: note})}
    end
  end

  def review(_, _), do: {:error, "Invalid review or stale revision"}

  defp expand(candidate, reviews) do
    symbol = Map.fetch!(@symbols, candidate["symbol_id"])
    file = Map.fetch!(@files, symbol["file_id"])

    candidate
    |> Map.put("symbol", symbol)
    |> Map.put("file", file)
    |> Map.put("facts", Enum.map(candidate["matched"], &Map.fetch!(@facts, &1)))
    |> Map.put("review", Map.get(reviews, candidate["id"]))
  end
end
