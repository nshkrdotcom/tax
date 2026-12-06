defmodule Tax.CatalogTest do
  use ExUnit.Case, async: true
  alias Tax.Knowledge.{Catalog, Matcher, Extractor}

  test "catalog IDs, source anchors and graph references are valid" do
    ids = Enum.map(Catalog.all(), & &1["id"])
    assert length(ids) == length(Enum.uniq(ids))

    for card <- Catalog.all() do
      nodes = Enum.map(card["nodes"], & &1["id"])
      assert card["initial"] in nodes

      for edge <- card["edges"] do
        assert edge["source"] in nodes
        assert edge["target"] in nodes
      end

      for id <- card["related"], do: assert(id in ids)

      for source <- card["sources"] do
        content = File.read!(source["path"])
        hash = :crypto.hash(:sha256, content) |> Base.encode16(case: :lower)

        assert hash == source["sha256"],
               "Run python3 scripts/build_catalog.py after source changes"

        lines = String.split(content, "\n")

        assert Enum.slice(lines, (source["start"] - 1)..(source["end"] - 1)) |> Enum.join("\n") ==
                 source["excerpt"]
      end
    end
  end

  test "syntax matcher returns candidate with explicit missing features" do
    {:ok, features} =
      Extractor.features(
        "defmodule Sample do\n use GenServer\n def handle_call(a, b, c), do: {a,b,c}\nend"
      )

    [first | _] = Matcher.rank(features)
    assert first.id == "genserver"
    assert first.score == 1.0
    assert first.status == "candidate"
    assert Matcher.rank([]) == []
  end
end
