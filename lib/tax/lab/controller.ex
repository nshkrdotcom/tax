defmodule Tax.Lab.Controller do
  @moduledoc "Shared, local-only lab coordinator. All browser operations use fixed typed dispatch."
  use GenServer
  alias Tax.Atlas.{Capture, Descriptor}
  alias Tax.Lab.{Channel, Pool, RunSupervisor, Scenarios, Storage, Store, Worker}
  alias Tax.Runtime.Observe

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def snapshot, do: GenServer.call(__MODULE__, :snapshot, 250)
  def command(request), do: GenServer.call(__MODULE__, {:command, request}, 8_000)
  def target_pid("lab.controller"), do: Process.whereis(__MODULE__)
  def target_pid("lab.pool"), do: Process.whereis(Pool)
  def target_pid("lab.channel"), do: Process.whereis(Channel)

  def target_pid(id) when id in ["lab.store", "lab.sink", "lab.authority"],
    do: Process.whereis(Store)

  def target_pid("lab.worker-a"), do: Process.whereis(Worker.name("a"))
  def target_pid("lab.worker-b"), do: Process.whereis(Worker.name("b"))
  def target_pid(_), do: nil

  @impl true
  def init(_) do
    {:ok,
     %{
       run_id: nil,
       run_pid: nil,
       readiness: "reset_required",
       jobs: %{},
       commands: [],
       paused: %{},
       monitors: %{},
       profile: "volatile",
       storage: nil,
       script: nil
     }}
  end

  defp view(s) do
    Map.take(s, [:run_id, :readiness, :jobs, :commands, :paused, :profile])
    |> Map.put(
      :script,
      if(s.script,
        do: Map.take(s.script, [:id, :status, :step, :total, :expected, :observed, :reason])
      )
    )
  end

  defp report(s, kind, fields),
    do: Capture.emit(s.run_id, "lab.controller", kind, fields, view(s))

  @impl true
  def handle_call(:snapshot, _, s), do: {:reply, view(s), s}

  def handle_call({:command, request}, _, s) do
    {result, next} = execute(request, s)
    {:reply, result, next}
  end

  defp execute(
         %{
           "schema_version" => "1.0.0",
           "command_id" => id,
           "expected_context" => context,
           "target" => %{"logical_id" => target, "expected_incarnation_id" => _},
           "name" => name,
           "args" => args
         } = request,
         s
       )
       when is_binary(id) and byte_size(id) in 1..64 and is_map(args) and is_map(context) do
    pid = target_pid(target)

    case validate_request(request, target, pid, s) do
      :ok -> execute_validated(id, name, target, args, pid, s)
      error -> {error, s}
    end
  end

  defp execute(_, s), do: {{:error, :invalid_request}, s}

  defp validate_request(request, target, pid, s) do
    %{
      "command_id" => id,
      "expected_context" => context,
      "target" => %{"expected_incarnation_id" => incarnation},
      "name" => name,
      "args" => args
    } = request

    capability =
      Enum.find(
        Descriptor.document()["capabilities"],
        &(&1["id"] == name and target in &1["targets"])
      )

    cond do
      is_nil(capability) ->
        {:error, :unsupported_command}

      not current_context?(context, s.run_id) ->
        {:error, :stale_context}

      not current_incarnation?(pid, incarnation) ->
        {:error, :stale_incarnation}

      Enum.any?(s.commands, &(&1.command_id == id)) ->
        {:error, :duplicate_command}

      not valid_args?(args, capability["args"]) ->
        {:error, :invalid_arguments}

      confirmation_missing?(capability, request) ->
        {:error, :confirmation_required}

      true ->
        :ok
    end
  end

  defp current_context?(context, run_id),
    do:
      context["vm_id"] == Observe.vm_id() and
        context["descriptor_revision"] == Descriptor.revision() and context["run_id"] == run_id

  defp current_incarnation?(pid, incarnation),
    do: is_pid(pid) and incarnation == Observe.incarnation(pid)

  defp confirmation_missing?(capability, request),
    do: capability["confirmation"] and request["confirmed"] != true

  defp execute_validated(id, name, target, args, pid, s) do
    cond do
      s.script && s.script.status == "running" && name not in ["cancel_scenario", "reset_lab"] ->
        {{:error, :scenario_active}, s}

      name != "reset_lab" and s.readiness != "ready" ->
        {{:error, :reset_required}, s}

      name != "reset_lab" and not critical_alive?(s) ->
        {{:error, :run_unavailable}, block(s)}

      true ->
        record_command(id, name, target, args, pid, s)
    end
  end

  defp record_command(id, name, target, args, pid, s) do
    report(s, "command_accepted", %{command_id: id, name: name, target: target})
    {outcome, next} = dispatch(name, target, args, s, pid)

    status =
      case outcome do
        :ok -> "observed"
        {:error, :outcome_unknown} -> "unknown"
        _ -> "rejected"
      end

    detail =
      case outcome do
        :ok -> "accepted operation completed; inspect owner evidence"
        {:error, reason} -> to_string(reason)
      end

    record = %{command_id: id, name: name, target: target, status: status, detail: detail}
    next = %{next | commands: Enum.take([record | next.commands], 64)}
    report(next, "command_" <> status, record)
    {outcome, next}
  end

  defp valid_args?(args, schema) do
    MapSet.new(Map.keys(args)) == MapSet.new(Map.keys(schema)) and
      Enum.all?(schema, fn {key, spec} -> valid_arg?(args[key], spec) end)
  end

  defp valid_arg?(value, %{"type" => "enum", "values" => values}), do: value in values

  defp valid_arg?(value, %{"type" => "integer", "min" => min, "max" => max}),
    do: is_integer(value) and value >= min and value <= max

  defp valid_arg?(value, %{"type" => "string", "max" => max}),
    do:
      is_binary(value) and String.valid?(value) and byte_size(value) in 1..max and
        not String.contains?(value, <<0>>)

  defp valid_arg?(_, _), do: false

  defp dispatch(name, target, args, s, pid) do
    cond do
      name in ["pause_worker", "resume_worker", "crash_worker"] ->
        worker_control(name, target, s, pid)

      name == "restart_sink" ->
        restart_store(s, pid)

      name in ["dispatch_granted", "retry_authorized", "reconcile"] ->
        worker_command(name, target, args, s, pid)

      true ->
        do_dispatch(name, target, args, s)
    end
  catch
    :exit, _ ->
      {{:error, :outcome_unknown},
       if(name in ["reset_lab", "restart_sink"], do: block(s), else: s)}
  end

  defp do_dispatch("reset_lab", _, %{"profile" => profile}, s) do
    s = stop_run(s)
    if s.storage, do: File.rm(s.storage)
    run = Observe.run_id()
    storage = if profile == "synced-file", do: Storage.create(run), else: {:ok, nil}

    with {:ok, path} <- storage,
         {:ok, pid} <-
           DynamicSupervisor.start_child(Tax.Lab.Runs, {RunSupervisor, {run, profile, path}}) do
      names = [Tax.Lab.Runs, RunSupervisor, Pool, Store, Channel]

      monitors =
        Map.new(names, fn name ->
          p = Process.whereis(name)
          {Process.monitor(p), {name, p}}
        end)

      next = %{
        s
        | run_id: run,
          run_pid: pid,
          readiness: "ready",
          jobs: %{},
          paused: %{},
          commands: [],
          monitors: monitors,
          profile: profile,
          storage: path,
          script: nil
      }

      try do
        :ok = Store.gate(true)

        baseline =
          Map.new(
            [
              {"lab.controller", self(), view(next)},
              {"lab.pool", Process.whereis(Pool), Pool.snapshot()},
              {"lab.store", Process.whereis(Store), Store.snapshot()},
              {"lab.channel", Process.whereis(Channel), Channel.snapshot()},
              {"lab.worker-a", Process.whereis(Worker.name("a")), Worker.snapshot("a")},
              {"lab.worker-b", Process.whereis(Worker.name("b")), Worker.snapshot("b")}
            ],
            fn {role, owner, state} ->
              {role, %{incarnation_id: Observe.incarnation(owner), state: state}}
            end
          )

        :ok = Capture.reset(run, baseline)
        report(next, "run_ready", %{})
        {:ok, next}
      catch
        :exit, _ -> {{:error, :start_failed}, block(next)}
      end
    else
      _ -> {{:error, :start_failed}, %{s | readiness: "blocked"}}
    end
  end

  defp do_dispatch("submit_job", _, %{"job_id" => job, "payload" => payload}, s),
    do: queue(s, job, payload)

  defp do_dispatch("surge_load", _, %{"count" => count}, s) do
    if map_size(s.jobs) + count <= 32 and pending_count(s) + count <= 8 do
      next =
        Enum.reduce(1..count, s, fn _, acc ->
          {:ok, next} = queue(acc, "job-" <> Observe.run_id(), "synthetic")
          next
        end)

      {:ok, next}
    else
      {{:error, :queue_full}, s}
    end
  end

  defp do_dispatch("set_capacity", _, %{"value" => value}, s), do: {Pool.resize(value), s}

  defp do_dispatch("hold_next_request", _, %{"worker_id" => w}, s),
    do: {Channel.rule(:hold, w), s}

  defp do_dispatch("drop_next_reply", _, %{"worker_id" => w}, s), do: {Channel.rule(:drop, w), s}

  defp do_dispatch("release_held_request", _, %{"message_id" => id}, s),
    do: {Channel.release(id), s}

  defp do_dispatch("transfer_authority", _, %{"job_id" => job, "worker_id" => worker}, s),
    do: grant(s, job, worker)

  defp do_dispatch("run_scenario", _, %{"scenario_id" => id}, s) do
    plan = Scenarios.steps(id)

    cond do
      is_nil(plan) ->
        {{:error, :unsupported_scenario}, s}

      id == "S07" and s.profile != "synced-file" ->
        {{:error, :synced_file_required}, s}

      map_size(s.jobs) != 0 or Pool.snapshot().held_count != 0 or
          Store.snapshot().commit_count != 0 ->
        {{:error, :fresh_reset_required}, s}

      true ->
        now = System.monotonic_time(:millisecond)

        script = %{
          id: id,
          token: Observe.run_id(),
          status: "running",
          step: 0,
          total: length(plan),
          plan: plan,
          deadline: now + 60_000,
          step_deadline: now + 10_000,
          expected: hd(plan).label,
          observed: nil,
          reason: nil,
          previous: nil
        }

        next = %{s | script: script}
        report(next, "scenario_started", %{scenario_id: id})
        schedule(next, 0)
        {:ok, next}
    end
  end

  defp do_dispatch("cancel_scenario", _, _, %{script: %{status: "running"} = script} = s) do
    next = %{
      s
      | script: %{
          script
          | status: "cancelled",
            reason: "Future steps cancelled; effects and faults are not rolled back"
        }
    }

    report(next, "scenario_cancelled", %{scenario_id: script.id})
    {:ok, next}
  end

  defp do_dispatch(_, _, _, s), do: {{:error, :unsupported_command}, s}

  defp worker_command("retry_authorized", target, %{"job_id" => job}, s, pid) do
    worker = worker_id(target)

    with %{phase: phase} when phase in [:done, :rejected] <- Worker.snapshot(pid),
         {:ok, next} <- grant(s, job, worker, pid) do
      {Worker.dispatch(pid, job), next}
    else
      {{:error, _} = error, next} -> {error, next}
      _ -> {{:error, :terminal_attempt_required}, s}
    end
  end

  defp worker_command("dispatch_granted", _, %{"job_id" => job}, s, pid) do
    with %{phase: :admitted, grant: grant} <- Worker.snapshot(pid),
         %{attempt_id: attempt, epoch: epoch, owner_incarnation: owner} <-
           Store.snapshot().records[job],
         true <-
           attempt == grant.attempt_id and epoch == grant.epoch and
             owner == grant.owner_incarnation do
      {Worker.dispatch(pid, job), s}
    else
      _ -> {{:error, :stale_or_missing_grant}, s}
    end
  end

  defp worker_command("reconcile", _, %{"job_id" => job}, s, pid),
    do: {Worker.reconcile(pid, job), s}

  defp worker_control(name, target, s, pid) do
    inc = Observe.incarnation(pid)

    case name do
      "pause_worker" ->
        :ok = :sys.suspend(pid, 500)
        next = %{s | paused: Map.put(s.paused, target, inc)}
        report(next, "worker_suspended", %{target: target, incarnation_id: inc})
        {:ok, next}

      "resume_worker" ->
        :ok = :sys.resume(pid, 500)
        next = %{s | paused: Map.delete(s.paused, target)}
        report(next, "worker_resumed", %{target: target, incarnation_id: inc})
        {:ok, next}

      "crash_worker" ->
        ref = Process.monitor(pid)
        Process.exit(pid, :kill)

        receive do
          {:DOWN, ^ref, :process, ^pid, _} ->
            next = %{s | paused: Map.delete(s.paused, target)}
            report(next, "worker_down", %{target: target, incarnation_id: inc})
            {:ok, next}
        after
          500 ->
            Process.demonitor(ref, [:flush])
            {{:error, :outcome_unknown}, s}
        end
    end
  end

  defp worker_id("lab.worker-a"), do: "a"
  defp worker_id("lab.worker-b"), do: "b"

  defp queue(s, job, payload) do
    if map_size(s.jobs) < 32 and pending_count(s) < 8 and not Map.has_key?(s.jobs, job) do
      next = %{s | jobs: Map.put(s.jobs, job, %{job_id: job, payload: payload, status: "queued"})}
      report(next, "job_queued", %{job_id: job})
      {:ok, next}
    else
      {{:error, :duplicate_or_full}, s}
    end
  end

  defp grant(s, job, worker, pid \\ nil) do
    pid = pid || Process.whereis(Worker.name(worker))
    target = "lab.worker-" <> worker

    with %{payload: payload} <- s.jobs[job],
         true <- is_pid(pid) and Process.whereis(Worker.name(worker)) == pid,
         true <- s.paused[target] != Observe.incarnation(pid),
         %{phase: phase} when phase in [:idle, :done, :rejected] <- Worker.snapshot(pid) do
      attempt = Observe.run_id()

      case Pool.acquire(attempt, pid) do
        :ok ->
          activate_grant(s, job, worker, pid, attempt, payload)

        error ->
          {error, s}
      end
    else
      _ -> {{:error, :worker_or_job_unavailable}, s}
    end
  end

  defp activate_grant(s, job, worker, pid, attempt, payload) do
    old = Store.snapshot().records[job]
    epoch = if old, do: old.epoch, else: 0

    result =
      with {:ok, record} <-
             Store.activate(job, epoch, attempt, Observe.incarnation(pid), payload),
           do: Worker.grant(pid, record)

    case result do
      :ok ->
        next =
          update_in(
            s.jobs[job],
            &Map.merge(&1, %{status: "admitted", attempt_id: attempt, worker_id: worker})
          )

        report(next, "job_admitted", %{job_id: job, worker_id: worker, attempt_id: attempt})
        {:ok, next}

      error ->
        Pool.release(attempt, pid)
        {error, s}
    end
  end

  defp pending_count(s), do: Enum.count(s.jobs, fn {_, job} -> job.status == "queued" end)

  # Acknowledged quiescent owner replacement only. No storage recovery claim across VM/OS failure.
  defp restart_store(s, old) do
    pool = Pool.snapshot()
    channel = Channel.snapshot()

    if pool.held_count == 0 and channel.pending_count == 0 and channel.held == [] do
      before = Store.snapshot() |> Map.drop([:profile, :write_gate])

      with :ok <- Store.gate(false), :ok <- Channel.prepare_restart(old) do
        replace_store(s, old, before)
      else
        _ -> {{:error, :restart_unavailable}, block(s)}
      end
    else
      {{:error, :quiescent_barrier_required}, s}
    end
  end

  defp replace_store(s, old, before) do
    report(s, "store_restart_expected", %{
      incarnation_id: Observe.incarnation(old),
      record_version: before.record_version
    })

    {ref, _} = Enum.find(s.monitors, fn {_, {name, pid}} -> name == Store and pid == old end)
    Process.demonitor(ref, [:flush])
    monitor = Process.monitor(old)
    Process.exit(old, :kill)

    receive do
      {:DOWN, ^monitor, :process, ^old, _} -> :ok
    after
      500 ->
        Process.demonitor(monitor, [:flush])
        exit(:restart_timeout)
    end

    replacement = wait_replacement(old, System.monotonic_time(:millisecond) + 1_500)
    after_state = Store.snapshot() |> Map.drop([:profile, :write_gate])

    next = %{
      s
      | monitors:
          s.monitors
          |> Map.delete(ref)
          |> Map.put(Process.monitor(replacement), {Store, replacement})
    }

    if s.profile == "synced-file" and after_state == before and
         Storage.read(s.storage, s.run_id) == {:ok, before} do
      :ok = Channel.attach_store(replacement)
      :ok = Store.gate(true)

      report(next, "store_reopened", %{
        incarnation_id: Observe.incarnation(replacement),
        record_version: after_state.record_version,
        independent_match: true
      })

      {:ok, next}
    else
      report(next, "store_replacement_blocked", %{
        incarnation_id: Observe.incarnation(replacement),
        record_version: after_state.record_version,
        previous_version: before.record_version,
        profile: s.profile
      })

      {{:error, :reset_required}, block(next)}
    end
  end

  defp wait_replacement(old, deadline) do
    pid = Process.whereis(Store)

    cond do
      is_pid(pid) and pid != old and Process.alive?(pid) ->
        pid

      System.monotonic_time(:millisecond) >= deadline ->
        exit(:replacement_timeout)

      true ->
        Process.sleep(10)
        wait_replacement(old, deadline)
    end
  end

  defp critical_alive?(s),
    do:
      Enum.all?(s.monitors, fn {_, {name, pid}} ->
        Process.whereis(name) == pid and Process.alive?(pid)
      end)

  defp stop_run(s) do
    for {ref, _} <- s.monitors, do: Process.demonitor(ref, [:flush])
    run = Process.whereis(RunSupervisor)

    if is_pid(run) and is_pid(Process.whereis(Tax.Lab.Runs)) do
      try do
        DynamicSupervisor.terminate_child(Tax.Lab.Runs, run)
      catch
        :exit, _ -> :ok
      end
    end

    %{s | run_pid: nil, monitors: %{}, readiness: "reset_required"}
  end

  defp block(s) do
    report(s, "run_blocked", %{reason: "critical owner lost; in-flight outcome may be unknown"})

    %{
      stop_run(s)
      | readiness: "blocked",
        script:
          if(s.script && s.script.status == "running",
            do: %{s.script | status: "failed", reason: "Run blocked"},
            else: s.script
          )
    }
  end

  defp schedule(s, delay),
    do: Process.send_after(self(), {:scenario_step, s.run_id, s.script.token}, delay)

  defp advance(s, observed) do
    script = s.script
    index = script.step + 1

    if index == script.total do
      next = %{
        s
        | script: %{
            script
            | step: index,
              status: "completed",
              observed: observed,
              expected: "All barriers observed"
          }
      }

      report(next, "scenario_completed", %{scenario_id: script.id})
      next
    else
      next = %{
        s
        | script: %{
            script
            | step: index,
              expected: Enum.at(script.plan, index).label,
              observed: observed,
              step_deadline: System.monotonic_time(:millisecond) + 10_000
          }
      }

      report(next, "scenario_step_observed", %{
        scenario_id: script.id,
        step: index,
        observed: observed
      })

      schedule(next, 0)
      next
    end
  end

  defp scenario_failed(s, reason) do
    next = %{s | script: %{s.script | status: "failed", reason: reason}}
    report(next, "scenario_failed", %{scenario_id: s.script.id, reason: reason})
    next
  end

  defp scenario_step(s) do
    script = s.script
    now = System.monotonic_time(:millisecond)

    cond do
      not critical_alive?(s) ->
        block(scenario_failed(s, "Critical owner lost"))

      now >= script.deadline or now >= script.step_deadline ->
        scenario_failed(s, "Barrier deadline exceeded")

      true ->
        scenario_action(s, Enum.at(script.plan, script.step).action)
    end
  catch
    :exit, _ -> scenario_failed(s, "Probe or operation unavailable")
  end

  defp scenario_action(s, {:barrier, name}) do
    script = s.script
    {ok, observed} = Scenarios.barrier(name, script.previous)

    if ok do
      advance(s, observed)
    else
      next = %{s | script: %{script | observed: observed}}
      schedule(next, 25)
      next
    end
  end

  defp scenario_action(s, :release_held) do
    case Channel.snapshot().held do
      [%{message_id: id}] ->
        scenario_command(s, "release_held_request", "lab.channel", %{"message_id" => id}, false)

      _ ->
        scenario_failed(s, "Expected exactly one held envelope")
    end
  end

  defp scenario_action(s, :crash_worker) do
    next = %{s | script: %{s.script | previous: Scenarios.current_inc("a")}}
    scenario_command(next, "crash_worker", "lab.worker-a", %{}, false)
  end

  defp scenario_action(s, {:command, name, target, args}),
    do: scenario_command(s, name, target, args, false)

  defp scenario_action(s, {:reject, name, target, args}),
    do: scenario_command(s, name, target, args, true)

  defp scenario_command(s, name, target, args, reject) do
    pid = target_pid(target)

    if is_pid(pid) do
      {result, next} = dispatch(name, target, args, s, pid)

      case {result, reject} do
        {:ok, false} ->
          advance(next, %{operation: name, acknowledgement: "ok"})

        {{:error, reason}, true} when reason != :outcome_unknown ->
          advance(next, %{operation: name, rejection: to_string(reason)})

        _ ->
          scenario_failed(next, "Unexpected command result: " <> inspect(result))
      end
    else
      scenario_failed(s, "Target unavailable")
    end
  end

  @impl true
  def handle_info(
        {:scenario_step, run, token},
        %{run_id: run, script: %{token: token, status: "running"}} = s
      ),
      do: {:noreply, scenario_step(s)}

  def handle_info({:lab_terminal, run, job, attempt, phase}, %{run_id: run} = s) do
    case s.jobs[job] do
      %{attempt_id: ^attempt} ->
        next = put_in(s.jobs[job].status, to_string(phase))
        report(next, "job_terminal_reported", %{job_id: job, attempt_id: attempt, phase: phase})
        {:noreply, next}

      _ ->
        {:noreply, s}
    end
  end

  def handle_info({:DOWN, ref, :process, _, _}, s) do
    if Map.has_key?(s.monitors, ref), do: {:noreply, block(s)}, else: {:noreply, s}
  end

  def handle_info(_, s), do: {:noreply, s}
end
