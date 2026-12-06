defmodule Tax.Knowledge.Catalog do
  @moduledoc "Versioned curated descriptors embedded at compile time, independently of LiveView."
  @path Path.expand("../../../priv/catalog/machinery.json", __DIR__)
  @external_resource @path
  @document @path |> File.read!() |> Jason.decode!()
  @cards Map.fetch!(@document, "mechanisms")
  def revision, do: @document["revision"]
  @index Map.new(@cards, &{&1["id"], &1})
  def all, do: @cards
  def get(id), do: Map.get(@index, id)
  def summary, do: Enum.map(@cards, &Map.take(&1, ~w(id title family description runtime lens)))

  # tax:source catalog
  def search(query) when is_binary(query) do
    tokens = query |> String.downcase() |> String.split(~r/\s+/, trim: true)

    Enum.filter(@cards, fn c ->
      text =
        String.downcase(Enum.join([c["title"], c["family"], c["description"] | c["tags"]], " "))

      Enum.all?(tokens, &String.contains?(text, &1))
    end)
  end
end
