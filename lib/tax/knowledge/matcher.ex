defmodule Tax.Knowledge.Matcher do
  @moduledoc "Deterministic ranking of pre-extracted structural features; never an automatic guarantee."
  @path Path.expand("../../../priv/catalog/rules.json", __DIR__)
  @external_resource @path
  @patterns @path |> File.read!() |> Jason.decode!() |> Map.fetch!("rules")
  def rank(features) when is_list(features) do
    set = MapSet.new(features)

    @patterns
    |> Enum.map(fn %{"id" => id, "required" => required} ->
      matched = Enum.filter(required, &MapSet.member?(set, &1))

      %{
        id: id,
        score: length(matched) / length(required),
        matched: matched,
        missing: required -- matched,
        status: "candidate"
      }
    end)
    |> Enum.filter(&(&1.score > 0))
    |> Enum.sort_by(&{-&1.score, &1.id})
  end
end
