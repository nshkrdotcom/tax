defmodule Tax.ApplicationAcceptanceTest do
  use ExUnit.Case, async: false
  alias Tax.Core.Session
  alias Tax.Knowledge.{Catalog, Discovery}
  alias Tax.Runtime.{Journal, Observe, Run}

  test "every adapter returns a correlated bounded result; model adapters match independent probes" do
    for id <- ~w(admission genserver delivery task supervisor registry pubsub) do
      session = Session.new(Catalog.get(id))
      run = Observe.run_id()
      manifest = Run.manifest(session, run, Run.epoch())
      assert {{:ok, message}, comparisons, capture} = Run.execute(session, run)
      observation = Journal.read(id, run)
      assert observation.events != []
      assert capture.dropped == 0
      assert Enum.all?(observation.events, &(&1.run_id == run and &1.mechanism == id))

      if id in ~w(admission genserver delivery) do
        assert length(comparisons) == length(session.frames)
        assert Enum.all?(comparisons, &(&1.status == "match"))
      else
        assert comparisons == []
      end

      done = Run.finish(manifest, "completed", message, Run.epoch(), comparisons, capture)
      refute Run.note_observation(done, observation, %{events: []}).observation_gap
      assert Journal.read(id, "unrelated").events == []
      if id == "registry", do: assert(Registry.lookup(Tax.Registry, run) == [])
    end
  end

  test "accepted capture IDs detect eviction even before the first poll" do
    session = Session.new(Catalog.get("admission"))
    run = Observe.run_id()
    manifest = Run.manifest(session, run, Run.epoch())
    assert {{:ok, message}, comparisons, capture} = Run.execute(session, run)
    before = Journal.read("admission", run)
    done = Run.finish(manifest, "completed", message, Run.epoch(), comparisons, capture)
    refute Run.note_observation(done, before, %{events: []}).observation_gap

    for i <- 1..256 do
      Observe.emit("journal", "acceptance-evict", "ingest", "Evict", %{i: i})
    end

    after_eviction = Journal.read("admission", run)
    assert after_eviction.events == []
    assert after_eviction.epoch == before.epoch
    assert Run.note_observation(done, after_eviction, %{events: []}).observation_gap
    lost = Run.note_observation(manifest, after_eviction, before)
    assert lost.observation_gap
    assert Run.note_observation(lost, before, %{events: []}).observation_gap
    assert done.status == "completed"
  end

  test "input boundaries are strict and session review is revision-bound" do
    session = Session.new(Catalog.get("admission"))
    action = %{"op" => "acquire", "key" => "D"}

    for capacity <- [1, 4], count <- [1, 16] do
      actions = List.duplicate(action, count)

      assert {:ok, accepted} =
               Session.configure(session, %{"capacity" => capacity, "actions" => actions})

      assert Session.actions(accepted) == actions
      assert Session.seek(accepted, -999).cursor == 0
      assert Session.seek(accepted, 999).cursor == count
    end

    index = Discovery.view(%{})
    [candidate | _] = index.candidates

    params = %{
      "id" => candidate["id"],
      "revision" => candidate["revision"],
      "decision" => "refined",
      "note" => ""
    }

    assert {:error, _} = Discovery.review(%{}, params)
    assert {:ok, reviewed} = Discovery.review(%{}, %{params | "note" => "Local review"})
    assert reviewed[candidate["id"]].decision == "refined"
    assert {:error, _} = Discovery.review(reviewed, %{params | "revision" => "obsolete"})
    assert Enum.all?(Discovery.view(%{}).candidates, &is_nil(&1["review"]))
  end
end
