defmodule Tax.CoreTest do
  use ExUnit.Case, async: true
  use ExUnitProperties
  alias Tax.Core.{Admission, Delivery, Explorer, Fence, Model, Session}
  alias Tax.Knowledge.Catalog

  property "arbitrary acquire and release sequences preserve the admission laws" do
    gen =
      StreamData.bind(StreamData.member_of(["acquire", "release"]), fn op ->
        StreamData.map(StreamData.member_of(["A", "B", "C", "D"]), &%{"op" => op, "key" => &1})
      end)

    check all(actions <- list_of(gen, max_length: 80), capacity <- integer(1..4)) do
      Enum.reduce(actions, Admission.initial(capacity), fn action, s ->
        {:ok, next, _fact} = Admission.step(s, action)
        assert Enum.all?(Admission.laws(next), fn {_, ok} -> ok end)
        next
      end)
    end
  end

  test "independent admission oracle rejects deliberate overcapacity and duplicate state" do
    assert Admission.laws(%{capacity: 1, held: ["A", "B"]})["CAP-1"] == false
    assert Admission.laws(%{capacity: 3, held: ["A", "A"]})["CAP-2"] == false
  end

  test "unknown is not failure and retry is blocked" do
    {:ok, running, _} = Delivery.step(Delivery.initial(), %{"op" => "dispatch"})
    {:ok, unknown, _} = Delivery.step(running, %{"op" => "timeout"})
    {:ok, same, _} = Delivery.step(unknown, %{"op" => "retry"})
    assert same == unknown
    assert same.phase == "unknown"
    assert same.evidence == "none"
  end

  test "stale and conflicting commits do not change the model sink" do
    {:ok, current, _} = Fence.step(Fence.initial(), %{"op" => "advance"})

    {:ok, denied, _} =
      Fence.step(current, %{"op" => "commit", "epoch" => 1, "key" => "k", "payload" => "X"})

    assert denied == current

    {:ok, committed, _} =
      Fence.step(current, %{"op" => "commit", "epoch" => 2, "key" => "k", "payload" => "X"})

    {:ok, conflict, _} =
      Fence.step(committed, %{"op" => "commit", "epoch" => 2, "key" => "k", "payload" => "Y"})

    assert conflict.effects == %{"k" => "X"}
    assert conflict.commit_count == 1
  end

  test "all curated model scenarios execute with known nodes and no false law" do
    for card <- Catalog.all(), scenario <- card["scenarios"] do
      frames = Model.frames(card, scenario)
      nodes = Enum.map(card["nodes"], & &1["id"])
      assert length(frames) == length(scenario["actions"]) + 1

      for frame <- frames do
        assert frame.node in nodes, "#{card["id"]}: #{frame.label}"
        assert Enum.all?(frame.laws, fn {_, value} -> value end)
      end
    end
  end

  test "Raft split and Paxos adoption retain intended safety outcomes" do
    raft = Catalog.get("raft")
    final = List.last(Model.frames(raft, hd(raft["scenarios"])))
    assert final.state.leaders == %{"2" => ["B"]}
    paxos = Catalog.get("paxos")
    final = List.last(Model.frames(paxos, hd(paxos["scenarios"])))
    assert final.state.chosen == ["X"]
    assert final.state.proposal == "X"
  end

  test "bounded exploration discloses limits, does not claim proof" do
    card = Catalog.get("admission")
    assert Explorer.check(card, 4, 512).status == "bounded_pass"
    assert Explorer.check(card, 4, 1).status == "inconclusive"
    assert Explorer.check(Catalog.get("core")).status == "not_applicable"
  end

  test "cursor bounds and deterministic replay" do
    s = Session.new(Catalog.get("admission"))
    assert Session.seek(s, -10).cursor == 0
    assert Session.seek(s, 999).cursor == length(s.frames) - 1
    assert s.frames == Session.new(s.card).frames
  end
end
