defmodule Tax.PreviewTest do
  use ExUnit.Case, async: true
  alias Tax.Core.{Model, Preview}
  alias Tax.Knowledge.Catalog

  test "every preview frame preserves executable state, label, node and order" do
    document = Preview.document(Catalog.all(), Catalog.revision())
    assert document.catalog_revision == Catalog.revision()

    for card <- Catalog.all(), scenario <- card["scenarios"] do
      expected = Model.frames(card, scenario)
      frames = document.frames[card["id"]][scenario["id"]]
      assert length(frames) == length(scenario["actions"]) + 1

      for {actual, executable} <- Enum.zip(frames, expected) do
        assert Map.drop(actual, [:laws, :provenance, :causal_parents]) ==
                 Map.drop(executable, [:laws, :provenance, :causal_parents])

        assert actual.provenance == "illustrative"
        assert actual.laws == %{} and actual.causal_parents == []
      end

      if card["id"] == "two-phase", do: assert(Enum.all?(frames, &(&1.state != %{})))
    end
  end

  test "rejected action and authored walkthroughs use the same frame projection" do
    card = Catalog.get("delivery")

    [initial, rejected, next] =
      Preview.frames(card, %{
        "actions" => [
          %{"op" => "retry"},
          %{"op" => "dispatch"}
        ]
      })

    assert rejected.outcome == "rejected" and rejected.node == nil
    assert rejected.state == initial.state and rejected.label =~ "Invalid action"
    assert next.node == "running"

    authored = Catalog.get("core")
    scenario = hd(authored["scenarios"])

    assert Enum.map(tl(Preview.frames(authored, scenario)), & &1.label) ==
             Enum.map(scenario["actions"], & &1["label"])
  end
end
