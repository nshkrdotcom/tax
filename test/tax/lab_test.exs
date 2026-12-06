defmodule Tax.LabTest do
  use ExUnit.Case, async: false
  alias Tax.Atlas.{Capture, Descriptor}
  alias Tax.Lab.{Channel, Controller, Pool, Store, Worker}
  alias Tax.Runtime.Observe

  setup do
    unless Process.whereis(Tax.Lab.Supervisor), do: start_supervised!(Tax.Lab.Supervisor)
    old = Application.get_env(:tax, :lab_timeout, 5_000)
    Application.put_env(:tax, :lab_timeout, 100)
    on_exit(fn -> Application.put_env(:tax, :lab_timeout, old) end)
    :ok
  end

  defp request(name, target, args \\ %{}) do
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
end
