defmodule Tax.NextCorrectnessTest do
  use ExUnit.Case, async: false
  alias Tax.Core.{Admission, Model, Raft, Session}
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.{Experiments, Journal, Ledger, Observe, Run, RunWorker}

  test "late conflicting vote cannot report an existing majority as a new success" do
    actions = [
      %{"op" => "term"},
      %{"op" => "candidate", "id" => "A"},
      %{"op" => "candidate", "id" => "B"},
      %{"op" => "vote", "from" => "C", "to" => "A"}
    ]

    elected =
      Enum.reduce(actions, Raft.initial(), fn action, state ->
        {:ok, next, _} = Raft.step(state, action)
        next
      end)

    assert elected.leaders == %{"1" => ["A"]}
    assert elected.votes == %{"A" => "A", "B" => "B", "C" => "A"}

    assert {:ok, ^elected, %{node: "split", label: label}} =
             Raft.step(elected, %{"op" => "vote", "from" => "B", "to" => "A"})

    assert label =~ "already voted for B"
    assert Raft.laws(elected) == %{"RAFT-1" => true}
  end

  test "owner serializes repeated and competing pulses without releasing existing keys" do
    {:ok, pid} = start_supervised({Ledger, []})
    assert {:ok, baseline, _} = Ledger.command(pid, %{"op" => "acquire", "key" => "heartbeat"})

    for key <- ["heartbeat", "pulse"] do
      if key == "heartbeat" do
        assert {^pid, [{%{node: "duplicate"}, ^baseline}]} = Ledger.pulse(pid, key)
      else
        for _ <- 1..3 do
          assert {^pid, [{%{node: "held"}, held}, {%{node: "released"}, ^baseline}]} =
                   Ledger.pulse(pid, key)

          assert held.held == ["heartbeat", "pulse"]
        end
      end
    end

    results =
      1..24
      |> Task.async_stream(fn _ -> Ledger.pulse(pid, "pulse") end, max_concurrency: 12)
      |> Enum.to_list()

    assert Enum.all?(results, fn {:ok, {owner, samples}} ->
             owner == pid and
               Enum.map(samples, fn {fact, _} -> fact.node end) ==
                 ["held", "released"] and
               Enum.all?(samples, fn {_, state} ->
                 Enum.all?(Map.values(Admission.laws(state)))
               end)
           end)

    assert Ledger.snapshot(pid) == baseline
    assert {:ok, full, _} = Ledger.command(pid, %{"op" => "acquire", "key" => "other"})
    assert {^pid, [{%{node: "denied"}, ^full}]} = Ledger.pulse(pid, "pulse")
    assert Ledger.snapshot(pid) == full
  end

  test "shared pulse captures real outcomes on both cards with one owner and no residual key" do
    baseline = Ledger.snapshot(Ledger)
    owner = Process.whereis(Ledger)
    incarnation = Observe.incarnation(owner)

    runs =
      Enum.map(1..3, fn _ -> Observe.run_id() end)

    concurrent_runs = Enum.map(1..6, fn _ -> Observe.run_id() end)

    for run <- runs do
      assert {{:ok, _}, [], capture} = Run.capture(fn -> {Experiments.pulse(run), []} end)
      assert capture.accepted == 4 and capture.dropped == 0
    end

    results =
      concurrent_runs
      |> Task.async_stream(fn run -> Run.capture(fn -> {Experiments.pulse(run), []} end) end,
        max_concurrency: 6
      )
      |> Enum.to_list()

    assert Enum.all?(results, fn {:ok, {{:ok, _}, [], capture}} ->
             capture.accepted == 4 and capture.dropped == 0
           end)

    assert Ledger.snapshot(Ledger) == baseline

    for run <- runs ++ concurrent_runs do
      [admission, genserver] = Enum.map(~w(admission genserver), &Journal.read(&1, run).events)

      for events <- [admission, genserver] do
        assert [held, released] = events
        assert held.node == "held" and released.node == "released"
        assert released.fields == baseline
        assert held.incarnation == incarnation and released.incarnation == incarnation
        assert held.instance == "shared-ledger" and released.instance == "shared-ledger"
        assert released.causal_parents == [held.event_id]
      end

      assert Enum.map(admission, & &1.fields) == Enum.map(genserver, & &1.fields)
    end
  end

  test "expected invalid command retains its barrier, samples owner and continues" do
    card = Catalog.get("delivery")
    actions = [%{"op" => "retry"}, %{"op" => "dispatch"}, %{"op" => "confirm"}]
    scenario = %{"id" => "rejection-test", "actions" => actions}
    session = Session.select(%{card | "scenarios" => [scenario]}, scenario)
    run = Observe.run_id()
    assert {{:ok, _}, [initial, rejected, dispatch, confirm], capture} = Run.execute(session, run)
    assert rejected.command_outcome == "expected_rejection"
    assert rejected.sample_status == "sampled" and rejected.status == "match"
    assert rejected.observed == initial.observed and rejected.event_id == nil
    assert dispatch.status == "match" and confirm.status == "match"
    assert capture.accepted == 3
    manifest = Run.manifest(session, run, Run.epoch())

    assert Run.finish(manifest, "completed", "test", Run.epoch(), [rejected], capture).observation_gap
  end

  test "missing probe and unexpected adapter reply remain distinct" do
    session = Session.new(Catalog.get("admission"))
    run = Observe.run_id()

    assert {{:error, _}, [initial, failed]} =
             Run.compare_steps(
               session,
               run,
               self(),
               fn _ -> {:error, :unexpected} end,
               fn ->
                 exit(:unavailable)
               end,
               "completed"
             )

    assert initial.sample_status == "unavailable"
    assert failed.status == "unknown" and failed.sample_status == "unavailable"
    assert failed.command_outcome == "unexpected_adapter_error"
    assert failed.event_id == nil
  end

  test "invalid model action is explicit and leaves the next valid frame reachable" do
    card = Catalog.get("delivery")
    scenario = %{"actions" => [%{"op" => "retry"}, %{"op" => "dispatch"}]}
    assert [initial, rejected, next] = Model.frames(card, scenario)
    assert rejected.outcome == "rejected" and rejected.node == nil
    assert rejected.state == initial.state and rejected.laws == %{}
    assert next.node == "running"
  end

  test "one remaining task slot reports nested capacity and retires the outer worker" do
    fillers =
      for _ <- 1..15 do
        {:ok, pid} =
          Task.Supervisor.start_child(Tax.TaskSupervisor, fn ->
            receive do
              :release -> :ok
            end
          end)

        pid
      end

    try do
      session = Session.new(Catalog.get("task"))
      task = RunWorker.start(self(), fn -> Run.execute(session, Observe.run_id()) end)
      assert {{:error, message}, [], _capture} = Task.await(task, 2_000)
      assert message =~ "capacity unavailable for nested task"
      refute RunWorker.capacity_error?(%RuntimeError{message: "unrelated failure"})
    after
      for pid <- fillers do
        Task.Supervisor.terminate_child(Tax.TaskSupervisor, pid)
      end
    end
  end
end
