defmodule Tax.Atlas.Self do
  @moduledoc "Bounded named and dynamic read-only probes. No raw PID, arbitrary process state or secret values."
  alias Tax.Atlas.{Capture, Sampler}
  alias Tax.Lab.{Channel, Controller, Pool, Store, Worker}
  alias Tax.Runtime.{Journal, Ledger, Observe}

  def sample do
    now = System.system_time(:millisecond)

    fixed =
      [
        {"app", Tax.Supervisor, &children/1},
        {"web.endpoint", TaxWeb.Endpoint, &children/1},
        {"runtime.ledger", Ledger, &GenServer.call(&1, :snapshot, 250)},
        {"runtime.registry", Tax.Registry,
         fn _ -> %{registered_keys: Registry.count(Tax.Registry)} end},
        {"runtime.pubsub", Tax.PubSub, fn _ -> nil end},
        {"runtime.tasks", Tax.TaskSupervisor,
         fn pid ->
           children = bounded(fn -> Task.Supervisor.children(pid) end)
           if is_nil(children), do: exit(:probe_unavailable)

           %{
             active_children: length(children),
             entries:
               Enum.map(
                 Enum.take(children, 16),
                 &%{kind: :task, incarnation_id: Observe.incarnation(&1)}
               ),
             max_children: 16
           }
         end},
        {"observation.journal", Journal,
         fn pid ->
           GenServer.call(pid, :atlas_snapshot, 250) |> Map.delete(:events)
         end},
        {"observation.sampler", Sampler, fn _ -> nil end},
        {"observation.capture", Capture,
         fn pid ->
           GenServer.call(pid, :read, 250)
           |> Map.drop([:records, :baseline, :independent_samples])
         end},
        {"lab.controller", Controller, &GenServer.call(&1, :snapshot, 250)},
        {"lab.runs", Tax.Lab.Runs, &children/1},
        {"lab.run", Tax.Lab.RunSupervisor, &children/1},
        {"lab.pool", Pool, &Pool.snapshot/1},
        {"lab.store", Store, &Store.snapshot/1},
        {"lab.channel", Channel, &Channel.snapshot/1},
        {"lab.worker-a", Worker.name("a"), &Worker.snapshot/1},
        {"lab.worker-b", Worker.name("b"), &Worker.snapshot/1}
      ]
      |> Map.new(fn {id, name, probe} -> {id, instance(id, name, probe, now)} end)

    {session, registered} = sessions(now)
    fixed = Map.put(fixed, "web.session", session)
    known = fixed |> Map.values() |> MapSet.new(& &1.incarnation_id)
    dynamic = dynamic_instances(registered, known)
    Map.merge(fixed, dynamic)
  end

  defp instance(id, name, probe, now) do
    with pid when is_pid(pid) <- Process.whereis(name),
         info when is_list(info) <- Process.info(pid, [:memory, :message_queue_len, :reductions]) do
      inc = Observe.incarnation(pid)
      sampled_at = System.system_time(:millisecond)
      # OTP system suspension is distinct from scheduler process status.
      system = if String.starts_with?(id, "lab.worker-"), do: system_status(pid), else: :running
      suspended = system == :suspended
      # Never send an ordinary state call to a worker whose system status
      # cannot be established; a bounded metric probe is still independent.
      state = probe_state(system, probe, pid)
      current = Process.whereis(name) == pid and Process.alive?(pid)

      %{
        physical_id: id,
        physical_instance_id: id,
        incarnation_id: inc,
        runtime_status:
          if(is_nil(system), do: "unknown", else: runtime_status(current, suspended)),
        state: if(current, do: state),
        state_origin: "independent_sample",
        sample_at_ms: sampled_at,
        quality: probe_quality(current, system, state),
        metrics: if(current, do: Map.new(info), else: %{})
      }
    else
      _ -> unavailable(id, now)
    end
  end

  defp probe_state(:running, probe, pid), do: safe(fn -> probe.(pid) end)
  defp probe_state(_, _, _), do: nil

  defp probe_quality(false, _, _),
    do: %{status: "unavailable", reason: "Owner replaced during probe"}

  defp probe_quality(true, nil, _),
    do: %{status: "unavailable", reason: "OTP system status unavailable; state probe skipped"}

  defp probe_quality(true, system, state),
    do: %{
      status: if(is_nil(state), do: "unavailable", else: "fresh"),
      reason: probe_reason(system == :suspended, state)
    }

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
    {counts, children} =
      bounded(fn ->
        {Supervisor.count_children(name), Supervisor.which_children(name)}
      end)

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
          {{{:atlas_session, :"$1"}, :"$2", :"$3"}, [], [{{:atlas, :"$1", :"$2", :"$3"}}]},
          {{{:workbench_session, :"$1"}, :"$2", :"$3"}, [],
           [{{:workbench, :"$1", :"$2", :"$3"}}]},
          {{{:workbench_run, :"$1"}, :"$2", :"$3"}, [], [{{:run, :"$1", :"$2", :"$3"}}]}
        ])
      end)

    rows = if is_list(rows), do: Enum.sort_by(rows, fn {kind, id, _, _} -> {kind, id} end)

    selected = select_registrations(rows)

    state =
      if rows do
        %{
          count: Enum.count(rows, fn {kind, _, _, _} -> kind != :run end),
          run_count: Enum.count(rows, fn {kind, _, _, _} -> kind == :run end),
          entries: Enum.map(selected, &registry_entry/1),
          omitted_count: max(0, length(rows) - length(selected))
        }
      end

    aggregate = %{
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

    {aggregate, selected}
  end

  defp select_registrations(nil), do: []

  defp select_registrations(rows) do
    rows
    |> Enum.group_by(fn {kind, _, _, _} -> registration_parent(kind) end)
    |> Enum.flat_map(fn {_, entries} -> Enum.take(entries, 32) end)
  end

  defp registration_parent(:run), do: "runtime.tasks"
  defp registration_parent(_), do: "web.session"

  defp registry_entry({kind, id, pid, metadata}) do
    %{
      kind: kind,
      id: id,
      incarnation_id: Observe.incarnation(pid),
      metadata: registration_metadata(metadata)
    }
  end

  defp registration_metadata(metadata) when is_map(metadata),
    do: Map.take(metadata, [:route, :mode, :mechanism, :run_id, :owner_session])

  defp registration_metadata(_), do: %{}

  # Only explicitly registered sessions/runs and known supervised children
  # are inspected. Multiple logical registrations can alias one PID.
  defp dynamic_instances(registered, known) do
    tasks = bounded(fn -> Task.Supervisor.children(Tax.TaskSupervisor) end) || []

    supervised =
      [
        {"app", Tax.Supervisor},
        {"web.endpoint", TaxWeb.Endpoint},
        {"lab.runs", Tax.Lab.Runs},
        {"lab.run", Tax.Lab.RunSupervisor}
      ]
      |> Enum.flat_map(&supervised_aliases/1)

    rows =
      Enum.map(registered, fn {kind, id, pid, metadata} ->
        parent = registration_parent(kind)
        {pid, parent, %{kind: kind, id: id, metadata: registration_metadata(metadata)}}
      end) ++ Enum.map(Enum.take(tasks, 16), &{&1, "runtime.tasks", %{kind: :task}}) ++ supervised

    rows
    |> Enum.group_by(fn {pid, _, _} -> pid end)
    |> Enum.reject(fn {pid, _} -> MapSet.member?(known, Observe.incarnation(pid)) end)
    |> Enum.sort_by(fn {pid, _} -> Observe.incarnation(pid) end)
    |> Enum.take(64)
    |> Enum.reduce(%{}, fn {pid, aliases}, acc ->
      case Process.info(pid, [:memory, :message_queue_len, :reductions, :status]) do
        nil ->
          acc

        info ->
          inc = Observe.incarnation(pid)
          id = "dynamic:" <> inc
          parents = aliases |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> Enum.sort()
          entries = Enum.map(aliases, &elem(&1, 2))

          sample = %{
            physical_id: hd(parents),
            physical_instance_id: id,
            logical_parents: parents,
            incarnation_id: inc,
            runtime_status: if(info[:status] == :suspended, do: "suspended", else: "running"),
            state: %{registrations: entries},
            state_origin: "independent_sample",
            sample_at_ms: System.system_time(:millisecond),
            quality: %{status: "fresh"},
            metrics: info |> Keyword.delete(:status) |> Map.new()
          }

          Map.put(acc, id, sample)
      end
    end)
  end

  defp supervised_aliases({parent, name}) do
    children = bounded(fn -> Supervisor.which_children(name) end) || []

    for {id, pid, type, _} <- Enum.take(children, 32), is_pid(pid) do
      child = if is_atom(id), do: Atom.to_string(id), else: "dynamic child"
      {pid, parent, %{kind: :supervised_child, child: child, type: type}}
    end
  end

  # Supervisor queries do not expose a timeout in their public APIs. Run one
  # fixed probe at a time outside the disposable experiment TaskSupervisor.
  # A timed-out worker is killed and its monitor drained before continuing.
  defp bounded(fun) do
    caller = self()
    token = make_ref()
    {pid, monitor} = spawn_monitor(fn -> send(caller, {token, safe(fun)}) end)

    receive do
      {^token, value} ->
        Process.demonitor(monitor, [:flush])
        value

      {:DOWN, ^monitor, :process, ^pid, _} ->
        nil
    after
      100 ->
        Process.exit(pid, :kill)

        receive do
          {:DOWN, ^monitor, :process, ^pid, _} -> :ok
        end

        receive do
          {^token, _} -> :ok
        after
          0 -> :ok
        end

        nil
    end
  end

  @doc "Read only the OTP system status; discard all debug and protocol state."
  def system_status(pid) do
    case safe(fn -> :sys.get_status(pid, 250) end) do
      {:status, ^pid, _, [_, status, _, _, _]} when status in [:running, :suspended] -> status
      _ -> nil
    end
  end

  def safe(fun) do
    fun.()
  rescue
    _ -> nil
  catch
    :exit, _ -> nil
  end
end
