defmodule Tax.LabTest do
  use ExUnit.Case, async: false
  alias Tax.Atlas.{Capture, Descriptor, Evidence}
  alias Tax.Lab.{Channel, Controller, Pool, Store, Worker}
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

  test "S08 suspended owner probe is unavailable without releasing its permit" do
    assert :ok = reset()
    script("S08")
    assert Store.snapshot().commit_count == 1
    assert Pool.snapshot().held_count == 0
    assert Enum.any?(Capture.read().records, &(&1.kind == "worker_suspended"))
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
    assert {:error, _} = command("restart_sink", "lab.sink")
    assert original.commit_count == 1
    refute Process.whereis(Store)
    assert Controller.snapshot().readiness != "ready"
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
end
