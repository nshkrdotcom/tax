defmodule Tax.Atlas.Descriptor do
  @moduledoc "Curated atlas data; graph relationships are declarations, not observations."
  @path Path.expand("../../../priv/catalog/atlas.json", __DIR__)
  @external_resource @path
  @document @path |> File.read!() |> Jason.decode!()
  @nodes Map.new(@document["nodes"], &{&1["id"], &1})
  @sources Map.new(@document["sources"], &{&1["id"], &1})

  def document, do: @document
  def revision, do: @document["descriptor_revision"]
  def node(id), do: Map.get(@nodes, id)
  def source(id), do: Map.get(@sources, id)

  def event_sources(role, kind) do
    get_in(@document, ["event_kinds", role, kind, "source_refs"]) || []
  end

  def physical_roles, do: @document["physical_roles"]
end
