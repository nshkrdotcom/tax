defmodule Tax.Core.Preview do
  @moduledoc "Pure illustrative export of the executable frame stream; never carries law verdicts."
  alias Tax.Core.Model

  def document(cards, revision) do
    %{
      schema_version: "1.0.0",
      catalog_revision: revision,
      frames:
        Map.new(cards, fn card ->
          {card["id"], Map.new(card["scenarios"], &{&1["id"], frames(card, &1)})}
        end)
    }
  end

  def frames(card, scenario) do
    card
    |> Model.frames(scenario)
    |> Enum.map(fn frame ->
      %{frame | provenance: "illustrative", laws: %{}, causal_parents: []}
    end)
  end
end
