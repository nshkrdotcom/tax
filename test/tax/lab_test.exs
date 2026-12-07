defmodule Tax.LabTest do
  use ExUnit.Case, async: false
  alias Tax.Atlas.{Capture, Descriptor, Evidence}
  alias Tax.Lab.{Channel, Controller, Pool, Scenarios, Storage, Store, Worker}
  alias Tax.Runtime.Observe

  setup do
    unless Process.whereis(Tax.Lab.Supervisor), do: start_supervised!(Tax.Lab.Supervisor)
    old = Application.get_env(:tax, :lab_timeout, 5_000)
    Application.put_env(:tax, :lab_timeout, 100)
    old_root = Application.get_env(:tax, :lab_storage_root)
    root = Path.join(System.tmp_dir!(), "tax-lab-test-" <> Observe.run_id())
    File.mkdir_p!(root)
    Application.put_env(:tax, :lab_storage_root, root)

    on_exit(fn ->
      Application.put_env(:tax, :lab_timeout, old)
      Application.delete_env(:tax, :lab_test_lost_ack)
      Application.delete_env(:tax, :lab_test_storage_fault)

      if old_root,
        do: Application.put_env(:tax, :lab_storage_root, old_root),
        else: Application.delete_env(:tax, :lab_storage_root)

      File.rm_rf!(root)
    end)

    :ok
  end

  defp request(name, target, args) do
    %{
      "schema_version" => "1.0.0",
      "command_id" => Observe.run_id(),
      "expected_context" => %{
        "vm_id" => Observe.vm_id(),
        "descriptor_revision" => Descriptor.revision(),
        "run_id" => Controller.snapshot().run_id
      },
      "target" => %{
        "logical_id" => target,
        "expected_incarnation_id" => Observe.incarnation(Controller.target_pid(target))
      },
      "name" => name,
      "expected_worker_incarnation_id" =>
        if(name == "transfer_authority",
          do: Observe.incarnation(Controller.target_pid("lab.worker-" <> args["worker_id"]))
        ),
      "args" => args,
      "confirmed" => true
    }
  end

  defp command(name, target, args \\ %{}), do: Controller.command(request(name, target, args))

  defp reset(profile \\ "volatile"),
    do: command("reset_lab", "lab.controller", %{"profile" => profile})

  defp eventually(fun, deadline \\ nil) do
    deadline = deadline || System.monotonic_time(:millisecond) + 10_000

    value =
      try do
        fun.()
      catch
        :exit, _ -> false
      end

    cond do
      value ->
        value

      System.monotonic_time(:millisecond) >= deadline ->
        flunk("Independent barrier did not become true")

      true ->
        Process.sleep(10)
        eventually(fun, deadline)
    end
  end

  defp script(id) do
    assert :ok = command("run_scenario", "lab.controller", %{"scenario_id" => id})

    result =
      eventually(fn ->
        case Controller.snapshot().script do
          %{status: status} = script when status in ["completed", "failed"] -> script
          _ -> false
        end
      end)

    assert result.status == "completed", inspect(result)
  end

  test "S01 actual clean job" do
    assert :ok = reset()
    script("S01")
    assert Store.snapshot().commit_count == 1
    assert Worker.snapshot("a").phase == :done
    assert Pool.snapshot().held_count == 0
    laws = Evidence.project(Capture.read(), %{}).laws
    assert Enum.find(laws, &(&1.law_id == "L3")).status == "passed"
  end

  test "S02 old held request rejected before B commits" do
    assert :ok = reset()
    script("S02")
    records = Capture.read().records
    rejected = Enum.find(records, &(&1.kind == "write_rejected"))
    commit = Enum.find(records, &(&1.kind == "effect_committed"))
    assert rejected.post_state.commit_count == 0
    assert rejected.capture_pos < commit.capture_pos
    assert Store.snapshot().commit_count == 1
    assert Worker.snapshot("a").phase == :rejected
    assert Worker.snapshot("b").phase == :done
  end

  test "S03 actual lost reply and explicit reuse followed by reconciliation" do
    assert :ok = reset()
    script("S03")
    assert Store.snapshot().commit_count == 1
    assert Pool.snapshot().held_count == 0
    kinds = Enum.map(Capture.read().records, & &1.kind)
    assert "message_dropped" in kinds
    assert "attempt_timeout" in kinds
    assert "duplicate_reused" in kinds
    assert "attempt_reconciled" in kinds
  end

  test "S05 real worker replacement releases only monitored attempt" do
    assert :ok = reset()
    old = Process.whereis(Worker.name("a"))
    script("S05")
    refute Process.alive?(old)
    assert Process.whereis(Worker.name("a")) != old
    assert Pool.snapshot().held_count == 0
    assert length(Channel.snapshot().held) == 1
  end

  test "S06 actual bounded queue and permit rejections" do
    assert :ok = reset()
    script("S06")
    assert Pool.snapshot().held_count == 0
    assert Store.snapshot().commit_count == 2
    assert map_size(Controller.snapshot().jobs) == 8

    records = Capture.read().records

    assert Enum.any?(records, fn event ->
             event.kind == "queue_rejected" and event.fields.queued_count == 8 and
               event.fields.guard_id == "queue-capacity"
           end)

    for kind <- ["permit_rejected", "resize_rejected"] do
      assert Enum.any?(records, fn event ->
               event.kind == kind and event.edge_id == "lab.controller:calls:lab.pool"
             end)
    end
  end

  test "S07 synced-file replacement survives actual Store process restart" do
    assert :ok = reset("synced-file")
    old = Process.whereis(Store)
    script("S07")
    refute Process.alive?(old)
    assert Process.whereis(Store) != old
    assert Store.snapshot().commit_count == 1
    assert Store.lookup("job").result == "applied:X"
  end

  test "transfer cannot acquire a permit for a replaced secondary target" do
    assert :ok = reset()
    assert :ok = command("submit_job", "lab.controller", %{"job_id" => "job", "payload" => "X"})

    stale =
      request("transfer_authority", "lab.authority", %{"job_id" => "job", "worker_id" => "a"})

    old = Controller.target_pid("lab.worker-a")
    assert :ok = command("crash_worker", "lab.worker-a")

    eventually(fn ->
      is_pid(Controller.target_pid("lab.worker-a")) and
        Controller.target_pid("lab.worker-a") != old
    end)

    before = Store.snapshot()
    assert {:error, :stale_incarnation} = Controller.command(stale)
    assert Store.snapshot() == before
    assert Pool.snapshot().held_count == 0
  end

  test "S09 reset while held and paused rejects an old request" do
    assert :ok = reset()
    assert :ok = command("submit_job", "lab.controller", %{"job_id" => "job", "payload" => "X"})
    assert :ok = command("hold_next_request", "lab.channel", %{"worker_id" => "a"})

    assert :ok =
             command("transfer_authority", "lab.authority", %{
               "job_id" => "job",
               "worker_id" => "a"
             })

    assert :ok = command("dispatch_granted", "lab.worker-a", %{"job_id" => "job"})
    eventually(fn -> length(Channel.snapshot().held) == 1 end)
    assert :ok = command("pause_worker", "lab.worker-a")
    stale = request("set_capacity", "lab.pool", %{"value" => 1})
    old_run = Controller.snapshot().run_id
    assert :ok = reset()
    refute old_run == Controller.snapshot().run_id
    assert {:error, :stale_context} = Controller.command(stale)
    assert Channel.snapshot().held == []
    assert Store.snapshot().commit_count == 0
    assert Pool.snapshot().held_count == 0
  end

  test "S04 conflicting requests use the real channel and preserve the Store" do
    assert :ok = reset()
    script("S04")
    assert Store.snapshot().commit_count == 1
    records = Capture.read().records
    assert Enum.count(records, &(&1.kind == "write_rejected")) == 5
    assert Enum.any?(records, &(&1.kind == "ingress_rejected"))
    assert Pool.snapshot().held_count == 0
  end

  test "Store rejects a future epoch and reuses an exact duplicate through Channel" do
    assert :ok = reset()
    script("S01")

    channel = Process.whereis(Channel)
    %{before: before, message_id: invalid_id} = Scenarios.conflict(:epoch)
    assert_receive {:lab_reply, ^channel, ^invalid_id, kind, result, _}, 1_000
    assert {kind, result} == {:write_rejected, :stale_authority}

    request = Enum.find(Capture.read().records, &(&1.kind == "effect_committed")).fields.request
    duplicate_id = Observe.run_id()

    Channel.submit(
      %{id: duplicate_id, pid: self(), worker: "scenario-probe", request: request},
      nil
    )

    assert_receive {:lab_reply, ^channel, ^duplicate_id, kind, result, _}, 1_000
    assert {kind, result} == {:duplicate_reused, before.records["job"].effect}
    assert Store.snapshot() == before
  end

  test "Pool rejects the next permit exactly at capacity" do
    assert :ok = reset()
    assert :ok = command("set_capacity", "lab.pool", %{"value" => 1})
    %{run_id: run} = Pool.snapshot()
    pool = Process.whereis(Pool)
    first = Controller.target_pid("lab.worker-a")
    second = Controller.target_pid("lab.worker-b")

    assert :ok = Pool.acquire(pool, run, "first", first)
    assert Pool.acquire(pool, run, "second", second) == {:error, :capacity}
    assert Pool.snapshot().held_count == 1
  end

  test "Pool rejects release by another incarnation and duplicate release" do
    assert :ok = reset()
    %{run_id: run} = Pool.snapshot()
    pool = Process.whereis(Pool)
    first = Controller.target_pid("lab.worker-a")
    second = Controller.target_pid("lab.worker-b")

    assert :ok = Pool.acquire(pool, run, "first", first)
    assert {:error, :not_owner} = Pool.release(pool, run, "first", second)
    assert Pool.snapshot().held_count == 1
    assert :ok = Pool.release(pool, run, "first", first)
    assert {:error, :not_owner} = Pool.release(pool, run, "first", first)
    assert :ok = Pool.acquire(pool, run, "second", second)
    assert {:error, :not_owner} = Pool.release(pool, run, "second", first)
    assert Pool.snapshot().held_count == 1
    assert :ok = Pool.release(pool, run, "second", second)
    assert Pool.snapshot().held_count == 0
  end

  test "S08 suspended owner probe is unavailable without releasing its permit" do
    assert :ok = reset()
    script("S08")
    assert Store.snapshot().commit_count == 1
    assert Pool.snapshot().held_count == 0
    assert Enum.any?(Capture.read().records, &(&1.kind == "worker_suspended"))
  end

  test "capture cap preserves the prefix while the real lab still commits and releases" do
    assert :ok = reset()

    assert Enum.reduce_while(1..520, nil, fn _, _ ->
             assert :ok = command("set_capacity", "lab.pool", %{"value" => 2})

             case Capture.head() do
               %{status: "capped"} -> {:halt, :capped}
               _ -> {:cont, nil}
             end
           end) == :capped

    capped = Capture.read()
    assert capped.head <= 512
    assert capped.bytes + capped.independent_sample_bytes <= 4 * 1024 * 1024
    assert Store.snapshot().commit_count == 0

    assert :ok = command("submit_job", "lab.controller", %{"job_id" => "job", "payload" => "X"})

    assert :ok =
             command("transfer_authority", "lab.authority", %{
               "job_id" => "job",
               "worker_id" => "a"
             })

    assert :ok = command("dispatch_granted", "lab.worker-a", %{"job_id" => "job"})

    eventually(fn ->
      Store.snapshot().commit_count == 1 and Worker.snapshot("a").phase == :done and
        Pool.snapshot().held_count == 0
    end)

    after_commit = Capture.read()
    assert after_commit.dropped > capped.dropped
    assert after_commit.records == capped.records
    assert {:ok, frame} = Capture.frame_at(after_commit, capped.run_id, capped.epoch, capped.head)
    assert frame.states["lab.store"].state.commit_count == 0
    assert Capture.prefix_quality(after_commit, frame.events, frame.pos).collector_loss
  end

  test "S09 script resets the active run and rejects the old context" do
    assert :ok = reset()
    previous = Controller.snapshot().run_id
    epoch = Capture.read().epoch
    script("S09")
    refute Controller.snapshot().run_id == previous
    assert {:error, :history_unavailable} = Capture.frame_at(Capture.read(), previous, epoch, 0)
    assert Pool.snapshot().held_count == 0
    assert Store.snapshot().commit_count == 0
  end

  test "volatile replacement does not promise recovery" do
    assert :ok = reset()
    script("S01")
    original = Store.snapshot()
    restart = request("restart_sink", "lab.sink", %{})
    assert {:error, :reset_required} = Controller.command(restart)
    assert original.commit_count == 1
    refute Process.whereis(Store)
    assert Controller.snapshot().readiness != "ready"

    capture = Capture.read()
    blocked = Enum.find(capture.records, &(&1.kind == "store_replacement_blocked"))
    assert blocked.fields.before.commit_count == 1
    assert blocked.fields.after.commit_count == 0
    assert blocked.fields.write_gate == "blocked"
    assert blocked.fields.channel_blocked
    assert blocked.edge_id == "lab.controller:calls:lab.sink"

    readbacks = Evidence.project(capture, %{}).command_readbacks

    assert Enum.any?(readbacks, fn row ->
             row.command_id == restart["command_id"] and
               row.domain_outcome == "blocked_run_owners_absent"
           end)

    assert Enum.any?(readbacks, fn row ->
             row.command_id == restart["command_id"] and
               row.domain_outcome == "store_replacement_blocked" and
               blocked.event_id in row.evidence_refs
           end)
  end

  test "missing synced record cannot reopen the old namespace" do
    assert :ok = reset("synced-file")
    script("S01")
    root = Application.fetch_env!(:tax, :lab_storage_root)
    run = Controller.snapshot().run_id
    file = Path.join([root, "tax-atlas-" <> Observe.vm_id(), run <> ".json"])
    assert :ok = File.rm(file)
    assert {:error, _} = command("restart_sink", "lab.sink")
    assert Controller.snapshot().readiness != "ready"
    refute File.exists?(file)
  end

  @tag capture_log: true
  test "failed authoritative file replacement cannot acknowledge a grant" do
    assert :ok = reset("synced-file")
    assert :ok = command("submit_job", "lab.controller", %{"job_id" => "job", "payload" => "X"})
    root = Application.fetch_env!(:tax, :lab_storage_root)
    run = Controller.snapshot().run_id
    file = Path.join([root, "tax-atlas-" <> Observe.vm_id(), run <> ".json"])
    assert :ok = File.rm(file)
    assert :ok = File.mkdir(file)

    assert {:error, _} =
             command("transfer_authority", "lab.authority", %{
               "job_id" => "job",
               "worker_id" => "a"
             })

    eventually(fn -> Controller.snapshot().readiness != "ready" end)
    refute Enum.any?(Capture.read().records, &(&1.kind == "authority_activated"))
    assert File.dir?(file)
  end

  test "lost permit, activation and worker-grant acknowledgements preserve actual outcomes" do
    for step <- [:acquire, :activate, :grant] do
      assert :ok = reset()
      assert :ok = command("submit_job", "lab.controller", %{"job_id" => "job", "payload" => "X"})
      old_run = Controller.snapshot().run_id
      old_worker = Controller.target_pid("lab.worker-a")
      Application.put_env(:tax, :lab_test_lost_ack, step)

      assert {:error, :outcome_unknown} =
               command("transfer_authority", "lab.authority", %{
                 "job_id" => "job",
                 "worker_id" => "a"
               })

      Application.delete_env(:tax, :lab_test_lost_ack)
      assert Controller.snapshot().readiness == "blocked"
      assert hd(Controller.snapshot().commands).status == "unknown"
      assert %{held_count: 1, attempts: [permit]} = Pool.snapshot()
      assert permit.owner_incarnation == Observe.incarnation(old_worker)
      assert Store.snapshot().commit_count == 0
      authority = Store.snapshot().records["job"]
      worker = Worker.snapshot("a")

      case step do
        :acquire ->
          assert is_nil(authority)
          assert worker.phase == :idle

        :activate ->
          assert authority.attempt_id == permit.attempt_id
          assert worker.phase == :idle

        :grant ->
          assert authority.attempt_id == permit.attempt_id
          assert worker.phase == :admitted
          assert worker.grant == authority
      end

      assert {:error, :reset_required} = command("set_capacity", "lab.pool", %{"value" => 1})
      assert Pool.snapshot().held_count == 1
      assert :ok = reset()
      refute Process.alive?(old_worker)
      refute Controller.snapshot().run_id == old_run
      assert Pool.snapshot().held_count == 0
      assert Store.snapshot().records == %{}
    end
  end

  test "a retry dispatch acknowledgement loss cannot restore the old attempt identity" do
    assert :ok = reset()
    script("S01")
    previous = Controller.snapshot().jobs["job"].attempt_id
    Application.put_env(:tax, :lab_test_lost_ack, :retry_dispatch)

    assert {:error, :outcome_unknown} =
             command("retry_authorized", "lab.worker-a", %{"job_id" => "job"})

    current = Controller.snapshot().jobs["job"].attempt_id
    refute current == previous
    assert Store.snapshot().records["job"].attempt_id == current
    assert Controller.snapshot().readiness == "blocked"
    eventually(fn -> Worker.snapshot("a").phase == :done end)
    eventually(fn -> Pool.snapshot().held_count == 0 end)
    assert Store.snapshot().commit_count == 1
    assert Controller.snapshot().jobs["job"].attempt_id == current
  end

  test "command audit rejects stale, duplicate and malformed intents without retaining input" do
    assert :ok = reset()
    request = request("set_capacity", "lab.pool", %{"value" => 1})
    assert :ok = Controller.command(request)
    assert {:error, :duplicate_command} = Controller.command(request)
    assert {:error, :invalid_request} = Controller.command(%{"sensitive" => "not-retained"})

    invalid = request("set_capacity", "lab.pool", %{"value" => 5})
    assert {:error, :invalid_arguments} = Controller.command(invalid)
    assert Pool.snapshot().capacity == 1
    assert Store.snapshot().commit_count == 0

    assert Enum.map(Controller.snapshot().rejections, & &1.reason) == [
             "invalid_arguments",
             "invalid_request",
             "duplicate_command"
           ]

    refute Jason.encode!(Capture.read()) =~ "not-retained"

    # The bounded visible history is not the deduplication horizon.
    for _ <- 1..33, do: assert(:ok = command("set_capacity", "lab.pool", %{"value" => 1}))
    refute Enum.any?(Controller.snapshot().commands, &(&1.command_id == request["command_id"]))
    assert {:error, :duplicate_command} = Controller.command(request)
  end

  test "real held request can commit after timeout without releasing its permit early" do
    assert :ok = reset()
    assert :ok = command("submit_job", "lab.controller", %{"job_id" => "job", "payload" => "X"})
    assert :ok = command("hold_next_request", "lab.channel", %{"worker_id" => "a"})

    assert :ok =
             command("transfer_authority", "lab.authority", %{
               "job_id" => "job",
               "worker_id" => "a"
             })

    assert :ok = command("dispatch_granted", "lab.worker-a", %{"job_id" => "job"})
    eventually(fn -> Worker.snapshot("a").phase == :unknown end)
    assert Pool.snapshot().held_count == 1
    assert Store.snapshot().commit_count == 0
    assert [held] = Channel.snapshot().held

    assert :ok =
             command("release_held_request", "lab.channel", %{"message_id" => held.message_id})

    eventually(fn -> Worker.snapshot("a").phase == :done end)
    eventually(fn -> Pool.snapshot().held_count == 0 end)
    assert Store.snapshot().commit_count == 1
    events = Capture.read().records
    held_event = Enum.find(events, &(&1.kind == "message_held"))
    released = Enum.find(events, &(&1.kind == "message_released"))
    assert held_event.event_id in released.causal_parents
  end

  test "controller replacement stops old run and requires explicit reset" do
    assert :ok = reset()
    old = Controller.target_pid("lab.controller")
    worker = Controller.target_pid("lab.worker-a")
    old_run = Controller.snapshot().run_id
    stale = request("set_capacity", "lab.pool", %{"value" => 1})
    Process.exit(old, :kill)

    eventually(fn ->
      pid = Controller.target_pid("lab.controller")

      is_pid(pid) and pid != old and not Process.alive?(worker) and
        is_pid(Process.whereis(Tax.Lab.Runs))
    end)

    assert Controller.snapshot().run_id == nil
    assert Controller.snapshot().readiness == "reset_required"
    assert {:error, :stale_context} = Controller.command(stale)
    assert :ok = reset()
    refute Controller.snapshot().run_id == old_run
    assert Pool.snapshot().held_count == 0
    assert Store.snapshot().commit_count == 0
  end

  @tag capture_log: true
  test "write, sync, close and rename failure leave the previous file authoritative" do
    for step <- [:write, :sync, :close, :rename] do
      assert :ok = reset("synced-file")
      assert :ok = command("submit_job", "lab.controller", %{"job_id" => "job", "payload" => "X"})
      run = Controller.snapshot().run_id
      root = Application.fetch_env!(:tax, :lab_storage_root)
      file = Path.join([root, "tax-atlas-" <> Observe.vm_id(), run <> ".json"])
      assert {:ok, before} = Storage.read(file, run)
      bytes = File.read!(file)
      Application.put_env(:tax, :lab_test_storage_fault, step)

      assert {:error, _} =
               command("transfer_authority", "lab.authority", %{
                 "job_id" => "job",
                 "worker_id" => "a"
               })

      Application.delete_env(:tax, :lab_test_storage_fault)
      assert File.read!(file) == bytes
      assert {:ok, ^before} = Storage.read(file, run)
      assert Path.wildcard(file <> ".tmp-*") == []
      refute Enum.any?(Capture.read().records, &(&1.kind == "authority_activated"))
      eventually(fn -> Controller.snapshot().readiness != "ready" end)
    end
  end

  test "command readback and retained sample are not a commit or a later observation" do
    assert :ok = reset()
    assert :ok = command("set_capacity", "lab.pool", %{"value" => 1})
    assert Pool.snapshot().capacity == 1
    record = hd(Controller.snapshot().commands)
    assert record.status == "observed"
    assert record.domain_outcome == "capacity_observed"
    capture = Capture.read()

    observed =
      Enum.find(capture.records, fn event ->
        event.kind == "command_owner_observed" and event.fields.command_id == record.command_id
      end)

    assert observed.fields.observation.pool.capacity == 1
    assert observed.event_id in record.evidence_refs
    assert Store.snapshot().commit_count == 0

    retained =
      eventually(fn ->
        current = Capture.read()

        Enum.find(current.independent_samples, fn entry ->
          get_in(entry, [:instances, "lab.pool", :state, :capacity]) == 1
        end)
      end)

    capture = Capture.read()
    assert {:ok, initial} = Capture.frame_at(capture, capture.run_id, capture.epoch, 0)
    refute get_in(initial, [:independent_samples, "lab.pool", :state, :capacity]) == 1

    assert {:ok, selected} =
             Capture.frame_at(capture, capture.run_id, capture.epoch, retained.position)

    assert selected.independent_samples["lab.pool"].state.capacity == 1
  end

  test "wrong reply result and old message identity cannot finish a real worker" do
    assert :ok = reset()
    assert :ok = command("submit_job", "lab.controller", %{"job_id" => "job", "payload" => "X"})
    assert :ok = command("hold_next_request", "lab.channel", %{"worker_id" => "a"})

    assert :ok =
             command("transfer_authority", "lab.authority", %{
               "job_id" => "job",
               "worker_id" => "a"
             })

    assert :ok = command("dispatch_granted", "lab.worker-a", %{"job_id" => "job"})
    eventually(fn -> Worker.snapshot("a").phase == :unknown end)
    worker = Controller.target_pid("lab.worker-a")
    channel = Controller.target_pid("lab.channel")
    held = hd(Channel.snapshot().held)
    grant = Worker.snapshot(worker).grant

    effect =
      Map.merge(
        Map.take(grant, [:operation_key, :payload, :epoch, :attempt_id, :owner_incarnation]),
        %{result: "applied:X"}
      )

    # Explicit test-only delivery of an invalid reply to the actual Worker.
    send(
      worker,
      {:lab_reply, channel, held.message_id, :effect_committed, %{effect | result: "wrong"}, nil}
    )

    assert Worker.snapshot(worker).phase == :unknown
    send(worker, {:lab_reply, channel, "old-message", :effect_committed, effect, nil})
    assert Worker.snapshot(worker).phase == :unknown
    assert Pool.snapshot().held_count == 1
    assert Store.snapshot().commit_count == 0

    assert :ok =
             command("release_held_request", "lab.channel", %{"message_id" => held.message_id})

    eventually(fn -> Worker.snapshot(worker).phase == :done end)
    assert Store.snapshot().commit_count == 1
  end
end
