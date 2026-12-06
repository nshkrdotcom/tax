defmodule Tax.RuntimeTest do
  use ExUnit.Case, async: false
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.{Experiments, Journal, Ledger, Observe}

  test "actual GenServer state checked independently of emitted events" do
    {:ok, pid} = start_supervised({Ledger, []})

    for key <- ["A", "B", "C", "A"] do
      assert {:ok, _, _} = Ledger.command(pid, %{"op" => "acquire", "key" => key})
    end

    assert Ledger.snapshot(pid) == %{capacity: 2, held: ["A", "B"]}
    {:ok, _, _} = Ledger.command(pid, %{"op" => "release", "key" => "A"})
    assert Ledger.snapshot(pid).held == ["B"]
  end

  test "actual concurrent callers cannot exceed the local admission bound" do
    {:ok, pid} = start_supervised({Ledger, []})

    1..12
    |> Task.async_stream(
      fn k -> Ledger.command(pid, %{"op" => "acquire", "key" => Integer.to_string(k)}) end,
      max_concurrency: 12
    )
    |> Enum.to_list()

    state = Ledger.snapshot(pid)
    assert length(state.held) == 2
    assert length(Enum.uniq(state.held)) == 2
  end

  test "each allowlisted experiment emits correlated observations" do
    for id <- ~w(admission genserver delivery task supervisor registry pubsub) do
      card = Catalog.get(id)
      run = Observe.run_id()
      scenario = hd(card["scenarios"])
      assert {:ok, _} = Experiments.execute(id, run, scenario["actions"])
      observations = Journal.read(id, run)
      assert observations.events != []
      assert Enum.all?(observations.events, &(&1.run_id == run and &1.provenance == "observed"))
      assert Journal.read(id, "not-this-run").events == []
    end
  end

  test "journal restart replaces the epoch and discards the previous run" do
    run = Observe.run_id()
    Observe.emit("journal", run, "ingest", "Before restart", %{})
    previous = Journal.read("journal", run)
    assert [_] = previous.events

    :ok = Supervisor.terminate_child(Tax.Supervisor, Journal)
    assert {:ok, _pid} = Supervisor.restart_child(Tax.Supervisor, Journal)

    current = Journal.read("journal", run)
    assert current.epoch != previous.epoch
    assert current.events == []
    assert current.evicted == 0
  end

  test "journal eviction is explicit; no fake continuity" do
    run = Observe.run_id()
    for i <- 1..270, do: Observe.emit("journal", run, "ingest", "Fixture observation", %{i: i})
    history = Journal.read("journal", run)
    assert length(history.events) == 256
    assert history.retained == 256
    assert history.evicted >= 14
    assert hd(history.events).fields.i == 15
    assert List.last(history.events).fields.i == 270
    assert Enum.all?(history.events, &(&1.journal_epoch == history.epoch))
  end
end
