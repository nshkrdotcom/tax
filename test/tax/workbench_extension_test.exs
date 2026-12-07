defmodule Tax.WorkbenchExtensionTest do
  use ExUnit.Case, async: false
  alias Tax.Core.{Admission, Comparison, Session}
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.{Journal, Ledger, LocalObservation, Observe, Run}

  test "finite inputs are strict and use the same reducer" do
    session = Session.new(Catalog.get("admission"))
    acquire = %{"op" => "acquire", "key" => "A"}
    actions = [acquire, %{"op" => "acquire", "key" => "B"}, acquire]

    assert {:ok, configured} =
             Session.configure(session, %{"capacity" => 1, "actions" => actions})

    assert Session.actions(configured) == actions
    assert List.last(configured.frames).state == %{capacity: 1, held: ["A"]}

    for invalid <- [0, 5, "1", nil] do
      assert {:error, _} =
               Session.configure(session, %{"capacity" => invalid, "actions" => actions})
    end

    for invalid <- [
          [],
          List.duplicate(acquire, 17),
          [%{"op" => "execute", "key" => "A"}],
          [%{"op" => "acquire", "key" => "outside"}]
        ] do
      assert {:error, _} = Session.configure(session, %{"capacity" => 1, "actions" => invalid})
    end
  end

  test "run comparisons use independent probes and stamped parent references" do
    s = Session.new(Catalog.get("admission"))
    run = Observe.run_id()
    manifest = Run.manifest(s, run, Run.epoch())
    assert {{:ok, _}, comparisons, capture} = Run.execute(s, run)
    assert length(comparisons) == length(s.frames)
    assert Enum.all?(comparisons, &(&1.status == "match"))
    assert capture.accepted == length(comparisons)
    assert capture.dropped == 0
    events = Journal.read("admission", run).events
    assert Enum.map(events, & &1.event_id) == Enum.map(comparisons, & &1.event_id)
    assert hd(events).causal_parents == []

    for {parent, child} <- Enum.zip(events, tl(events)) do
      assert child.causal_parents == [parent.event_id]
      assert child.revision == Catalog.revision()
      assert byte_size(child.source_sha256) == 64
      assert child.incarnation == parent.incarnation
    end

    done = Run.finish(manifest, "completed", "test", Run.epoch(), comparisons, capture)
    refute done.observation_gap
  end

  test "independent probe rejects controlled broken owner states without weakening laws" do
    {:ok, pid} = start_supervised({Ledger, [capacity: 1]})
    assert {:ok, _, _} = Ledger.command(pid, %{"op" => "acquire", "key" => "A"})
    expected = %{capacity: 1, held: ["A"]}
    assert Comparison.compare(expected, Ledger.snapshot(pid)).status == "match"

    for bad <- [["A", "B"], ["A", "A"]] do
      :sys.replace_state(pid, fn s -> %{s | model: %{capacity: 1, held: bad}} end)
      sampled = Ledger.snapshot(pid)
      assert Comparison.compare(expected, sampled).status == "mismatch"
      refute Enum.all?(Map.values(Admission.laws(sampled)))
    end

    assert Comparison.compare(expected, nil).status == "unknown"
    assert Comparison.compare(expected, %{capacity: 1}).status == "unknown"
  end

  test "unavailable and replaced journal cannot establish continuity" do
    s = Session.new(Catalog.get("admission"))
    run = Observe.run_id()
    manifest = Run.manifest(s, run, Run.epoch())
    event = Observe.emit("admission", run, "ready", "Before stop")
    :ok = Supervisor.terminate_child(Tax.Supervisor, Journal)

    try do
      assert Run.epoch() == nil
      assert Run.note_epoch(manifest, nil).observation_gap

      assert {:error, :observation_unavailable} =
               Observe.emit("admission", run, "ready", "Missing collector")
    after
      {:ok, _} = Supervisor.restart_child(Tax.Supervisor, Journal)
    end

    next =
      Observe.emit("admission", run, "ready", "After restart", %{},
        causal_parents: [event.event_id]
      )

    assert next.causal_parents == []
    assert next.missing_parents == [event.event_id]
    assert Run.note_epoch(manifest, next.journal_epoch).observation_gap
  end

  test "observation read is opt-in, scoped and capped" do
    old = Application.get_env(:tax, :local_observation_token)

    on_exit(fn ->
      if old,
        do: Application.put_env(:tax, :local_observation_token, old),
        else: Application.delete_env(:tax, :local_observation_token)
    end)

    Application.delete_env(:tax, :local_observation_token)
    token = Observe.run_id()
    run = Observe.run_id()
    assert {:error, _} = LocalObservation.read(token, "journal", run)
    Application.put_env(:tax, :local_observation_token, token)
    assert {:error, _} = LocalObservation.read("not-authorized", "journal", run)
    assert {:error, _} = LocalObservation.read(token, "journal", run, 65)
    for _ <- 1..3, do: Observe.emit("journal", run, "ingest", "Scoped event")
    assert {:ok, result} = LocalObservation.read(token, "journal", run, 1)
    assert length(result.events) == 1
    assert result.omitted_by_read_limit == 2
  end

  test "emitter budget reports rejected samples instead of inventing evidence" do
    Observe.begin_capture()
    run = Observe.run_id()
    for _ <- 1..65, do: Observe.emit("journal", run, "ingest", "Bounded sample")
    assert %{attempted: 65, accepted: 64, dropped: 1} = Observe.end_capture()
  end
end
