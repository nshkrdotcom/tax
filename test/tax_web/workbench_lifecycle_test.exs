defmodule TaxWeb.WorkbenchLifecycleTest do
  use ExUnit.Case, async: false
  alias Phoenix.LiveView.Socket
  alias Tax.Runtime.RunWorker
  alias TaxWeb.WorkbenchLive

  setup do
    test = self()
    id = make_ref()

    :ok =
      :telemetry.attach(
        id,
        [:tax, :observation, :accepted],
        fn _, _, event, owner ->
          if event.mechanism == "admission" and is_nil(Process.get(:tax_test_held)) do
            Process.put(:tax_test_held, true)
            send(owner, {:barrier, self(), event.event_id})

            receive do
              :release -> :ok
            after
              5_000 -> :ok
            end
          end
        end,
        test
      )

    on_exit(fn -> :telemetry.detach(id) end)
    {:ok, socket} = WorkbenchLive.mount(%{}, %{}, %Socket{})
    %{socket: socket}
  end

  test "cancel owns terminal status and ignores old result, DOWN and deadline", %{socket: socket} do
    active = start_run(socket)
    old = active.assigns.task
    assert_receive {:barrier, pid, _}, 2_000
    assert pid == old.pid
    monitor = Process.monitor(pid)
    {:noreply, cancelled} = event(active, "cancel")
    assert_receive {:DOWN, ^monitor, :process, ^pid, _}, 2_000
    assert cancelled.assigns.manifest.status == "cancelled"
    assert cancelled.assigns.manifest.observation_gap
    assert cancelled.assigns.task == nil
    assert_stale(cancelled, old)

    newer = start_run(cancelled)
    assert_receive {:barrier, new_pid, _}, 2_000
    assert newer.assigns.run != cancelled.assigns.run
    assert_stale(newer, old)
    send(new_pid, :release)
    completed = result(newer)
    assert completed.assigns.manifest.status == "completed"
    assert_stale(completed, newer.assigns.task)
  end

  test "deadline before result and result before deadline each finalize once", %{socket: socket} do
    active = start_run(socket)
    old = active.assigns.task
    assert_receive {:barrier, pid, _}, 2_000
    ref = old.ref
    monitor = Process.monitor(pid)
    {:noreply, failed} = WorkbenchLive.handle_info({:run_timeout, ref}, active)
    assert_receive {:DOWN, ^monitor, :process, ^pid, _}, 2_000
    assert failed.assigns.manifest.status == "failed"
    assert failed.assigns.manifest.message =~ "deadline exceeded"
    assert_stale(failed, old)

    newer = start_run(failed)
    assert_receive {:barrier, new_pid, _}, 2_000
    send(new_pid, :release)
    done = result(newer)
    assert done.assigns.manifest.status == "completed"
    assert_stale(done, newer.assigns.task)
  end

  test "scenario replacement rejects old messages and keeps fresh selection", %{socket: socket} do
    active = start_run(socket)
    old = active.assigns.task
    assert_receive {:barrier, _, _}, 2_000

    {:noreply, next} =
      WorkbenchLive.handle_event("tax", %{"action" => "scenario", "id" => "identity"}, active)

    assert next.assigns.session.scenario == "identity"
    assert next.assigns.manifest == nil
    assert next.assigns.task == nil
    assert_stale(next, old)
  end

  test "abrupt owner death kills the task and its linked isolated child" do
    parent = self()

    owner =
      spawn(fn ->
        task =
          RunWorker.start(self(), fn ->
            {:ok, child} = Tax.Runtime.Ledger.start_link([])
            send(parent, {:owned, self(), child})

            receive do
              :release -> :ok
            end
          end)

        send(parent, {:task, task.pid})

        receive do
          :release -> :ok
        end
      end)

    assert_receive {:task, worker}, 2_000
    assert_receive {:owned, ^worker, child}, 2_000
    worker_ref = Process.monitor(worker)
    child_ref = Process.monitor(child)
    Process.exit(owner, :kill)
    assert_receive {:DOWN, ^worker_ref, :process, ^worker, _}, 2_000
    assert_receive {:DOWN, ^child_ref, :process, ^child, _}, 2_000
  end

  defp event(socket, action), do: WorkbenchLive.handle_event("tax", %{"action" => action}, socket)

  defp start_run(socket) do
    {:noreply, active} = event(socket, "run")
    assert active.assigns.manifest.status == "running"
    active
  end

  defp result(socket) do
    ref = socket.assigns.task.ref
    assert_receive {^ref, payload}, 2_000
    {:noreply, done} = WorkbenchLive.handle_info({ref, payload}, socket)
    done
  end

  defp assert_stale(socket, task) do
    for message <- [
          {task.ref, {{:ok, "late result"}, [], nil}},
          {:DOWN, task.ref, :process, task.pid, :normal},
          {:run_timeout, task.ref}
        ] do
      assert {:noreply, ^socket} = WorkbenchLive.handle_info(message, socket)
    end
  end
end
