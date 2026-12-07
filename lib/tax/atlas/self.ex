defmodule Tax.Atlas.Self do
  @moduledoc "Fixed, bounded, read-only probes. No raw PID, arbitrary process state or secret values."
  alias Tax.Atlas.{Capture, Sampler}
  alias Tax.Lab.{Channel, Controller, Pool, Store, Worker}
  alias Tax.Runtime.{Journal, Ledger, Observe}

  def sample do
    now = System.system_time(:millisecond)
    controller_pid = Process.whereis(Controller)

    controller =
      if is_pid(controller_pid),
        do: safe(fn -> GenServer.call(controller_pid, :snapshot, 250) end)

    [
      {"app", Tax.Supervisor, fn -> children(Tax.Supervisor) end},
      {"web.endpoint", TaxWeb.Endpoint, fn -> children(TaxWeb.Endpoint) end},
      {"runtime.ledger", Ledger, fn -> GenServer.call(Ledger, :snapshot, 250) end},
      {"runtime.registry", Tax.Registry,
       fn -> %{registered_keys: Registry.count(Tax.Registry)} end},
      {"runtime.pubsub", Tax.PubSub, fn -> nil end},
      {"runtime.tasks", Tax.TaskSupervisor,
       fn ->
         %{
           active_children: length(Task.Supervisor.children(Tax.TaskSupervisor)),
           entries:
             Task.Supervisor.children(Tax.TaskSupervisor)
             |> Enum.take(16)
             |> Enum.map(&%{incarnation_id: Observe.incarnation(&1)}),
           max_children: 16
         }
       end},
      {"observation.journal", Journal, fn -> Journal.atlas_snapshot() |> Map.delete(:events) end},
      {"observation.sampler", Sampler, fn -> nil end},
      {"observation.capture", Capture,
       fn -> Capture.read() |> Map.drop([:records, :baseline, :independent_samples]) end},
      {"lab.controller", Controller,
       fn -> if Process.whereis(Controller) == controller_pid, do: controller end},
      {"lab.runs", Tax.Lab.Runs, fn -> children(Tax.Lab.Runs) end},
      {"lab.run", Tax.Lab.RunSupervisor, fn -> children(Tax.Lab.RunSupervisor) end},
      {"lab.pool", Pool, fn -> Pool.snapshot() end},
      {"lab.store", Store, fn -> Store.snapshot() end},
      {"lab.channel", Channel, fn -> Channel.snapshot() end},
      {"lab.worker-a", Worker.name("a"), fn -> Worker.snapshot("a") end},
      {"lab.worker-b", Worker.name("b"), fn -> Worker.snapshot("b") end}
    ]
    |> Map.new(fn {id, name, probe} -> {id, instance(id, name, probe, controller, now)} end)
    |> Map.put("web.session", sessions(now))
  end

  defp instance(id, name, probe, controller, now) do
    with pid when is_pid(pid) <- Process.whereis(name),
         info when is_list(info) <- Process.info(pid, [:memory, :message_queue_len, :reductions]) do
      inc = Observe.incarnation(pid)
      suspended = controller && get_in(controller, [:paused, id]) == inc
      state = if suspended, do: nil, else: safe(probe)
      current = Process.whereis(name) == pid and Process.alive?(pid)

      %{
        physical_id: id,
        physical_instance_id: id,
        incarnation_id: inc,
        runtime_status: runtime_status(current, suspended),
        state: if(current, do: state),
        state_origin: "independent_sample",
        sample_at_ms: System.system_time(:millisecond),
        quality: %{
          status: if(current && state != nil, do: "fresh", else: "unavailable"),
          reason: probe_reason(suspended, state)
        },
        metrics: if(current, do: Map.new(info), else: %{})
      }
    else
      _ -> unavailable(id, now)
    end
  end

  defp runtime_status(false, _), do: "unknown"
  defp runtime_status(true, true), do: "suspended"
  defp runtime_status(true, _), do: "running"

  defp probe_reason(true, _), do: "owner suspended; state probe skipped"
  defp probe_reason(_, nil), do: "no safe state probe or probe unavailable"
  defp probe_reason(_, _), do: nil

  defp unavailable(id, now),
    do: %{
      physical_id: id,
      physical_instance_id: id,
      incarnation_id: nil,
      runtime_status: "unknown",
      state: nil,
      state_origin: "independent_sample",
      sample_at_ms: now,
      quality: %{status: "unavailable", reason: "registered process not present"},
      metrics: %{}
    }

  defp children(name) do
    counts = Supervisor.count_children(name)
    children = Supervisor.which_children(name)

    %{
      active: counts.active,
      specs: counts.specs,
      supervisors: counts.supervisors,
      workers: counts.workers,
      children:
        children
        |> Enum.take(32)
        |> Enum.map(fn {id, pid, type, _modules} ->
          %{
            id: if(is_atom(id), do: Atom.to_string(id), else: "dynamic child"),
            type: type,
            incarnation_id: if(is_pid(pid), do: Observe.incarnation(pid)),
            status: if(is_pid(pid) and Process.alive?(pid), do: "present", else: "unavailable")
          }
        end),
      omitted_count: max(0, length(children) - 32)
    }
  end

  defp sessions(now) do
    rows =
      safe(fn ->
        Registry.select(Tax.Registry, [
          {{{:atlas_session, :"$1"}, :"$2", :_}, [], [{{:atlas, :"$1", :"$2"}}]},
          {{{:workbench_session, :"$1"}, :"$2", :_}, [], [{{:workbench, :"$1", :"$2"}}]},
          {{{:workbench_run, :"$1"}, :"$2", :_}, [], [{{:run, :"$1", :"$2"}}]}
        ])
      end)

    state =
      if is_list(rows),
        do: %{
          count: length(rows),
          entries:
            Enum.take(rows, 32)
            |> Enum.map(fn {kind, id, pid} ->
              %{kind: kind, id: id, incarnation_id: Observe.incarnation(pid)}
            end),
          omitted_count: max(0, length(rows) - 32)
        },
        else: nil

    %{
      physical_id: "web.session",
      physical_instance_id: "web.session",
      incarnation_id: nil,
      runtime_status: "unknown",
      state: state,
      state_origin: "independent_sample",
      sample_at_ms: now,
      quality: %{status: if(state, do: "fresh", else: "unavailable")},
      metrics: %{}
    }
  end

  def safe(fun) do
    fun.()
  rescue
    _ -> nil
  catch
    :exit, _ -> nil
  end
end
