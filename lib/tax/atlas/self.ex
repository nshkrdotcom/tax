defmodule Tax.Atlas.Self do
  @moduledoc "Fixed, bounded, read-only probes. No raw PID, arbitrary process state or secret values."
  alias Tax.Runtime.{Journal, Ledger, Observe}
  alias Tax.Lab.{Channel, Controller, Pool, Store, Worker}

  def sample do
    now = System.system_time(:millisecond)
    controller = safe(fn -> Controller.snapshot() end)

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
           max_children: 16
         }
       end},
      {"observation.journal", Journal, fn -> Journal.atlas_snapshot() |> Map.delete(:events) end},
      {"observation.sampler", Tax.Atlas.Sampler, fn -> nil end},
      {"observation.capture", Tax.Atlas.Capture,
       fn -> Tax.Atlas.Capture.read() |> Map.drop([:records, :baseline]) end},
      {"lab.controller", Controller, fn -> controller end},
      {"lab.runs", Tax.Lab.Runs, fn -> children(Tax.Lab.Runs) end},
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
    pid = Process.whereis(name)

    if is_pid(pid) do
      inc = Observe.incarnation(pid)
      info = Process.info(pid, [:memory, :message_queue_len, :reductions, :status])

      if info do
        suspended = controller && get_in(controller, [:paused, id]) == inc
        state = if suspended, do: nil, else: safe(probe)
        current = Process.whereis(name) == pid and Process.alive?(pid)

        %{
          physical_id: id,
          physical_instance_id: id,
          incarnation_id: inc,
          runtime_status:
            if(not current, do: "unknown", else: if(suspended, do: "suspended", else: "running")),
          state: if(current, do: state),
          state_origin: "independent_sample",
          sample_at_ms: now,
          quality: %{
            status: if(current && state != nil, do: "fresh", else: "unavailable"),
            reason:
              if(suspended,
                do: "owner suspended; state probe skipped",
                else: if(state == nil, do: "no safe state probe or probe unavailable")
              )
          },
          metrics:
            if(current,
              do: Map.new(Keyword.take(info, [:memory, :message_queue_len, :reductions])),
              else: %{}
            )
        }
      else
        unavailable(id, now)
      end
    else
      unavailable(id, now)
    end
  end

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

    %{
      active: counts.active,
      specs: counts.specs,
      supervisors: counts.supervisors,
      workers: counts.workers
    }
  end

  defp sessions(now) do
    rows =
      safe(fn ->
        Registry.select(Tax.Registry, [
          {{{:atlas_session, :"$1"}, :"$2", :_}, [], [{{:"$1", :"$2"}}]}
        ])
      end)

    state =
      if is_list(rows),
        do: %{
          count: length(rows),
          entries:
            Enum.take(rows, 32)
            |> Enum.map(fn {id, pid} -> %{id: id, incarnation_id: Observe.incarnation(pid)} end),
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
