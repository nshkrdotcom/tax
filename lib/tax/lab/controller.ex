defmodule Tax.Lab.Controller do
  @moduledoc "Shared, local-only lab coordinator. All browser operations use fixed typed dispatch."
  use GenServer
  alias Tax.Atlas.{Capture, Descriptor, Self}
  alias Tax.Lab.{Channel, Pool, RunSupervisor, Scenarios, Storage, Store, Worker}
  alias Tax.Runtime.Observe
  @test_faults Application.compile_env(:tax, :lab_test_faults, false)

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def recover_capture, do: GenServer.call(__MODULE__, :recover_capture, 3_000)
  def snapshot, do: GenServer.call(__MODULE__, :snapshot, 250)

  def command(request) do
    {result, _context} = command_with_context(request)
    result
  end

  def command_with_context(request), do: GenServer.call(__MODULE__, {:command, request}, 8_000)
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
       command_ids: MapSet.new(),
       rejections: [],
       paused: %{},
       monitors: %{},
       profile: "volatile",
       storage: nil,
       script: nil
     }}
  end

  defp view(s) do
    Map.take(s, [:run_id, :readiness, :jobs, :commands, :rejections, :paused, :profile])
    |> Map.put(
      :script,
      if(s.script,
        do:
          Map.take(s.script, [:id, :token, :status, :step, :total, :expected, :observed, :reason])
      )
    )
  end

  defp report(s, kind, fields, opts \\ []),
    do: Capture.emit(s.run_id, "lab.controller", kind, fields, view(s), opts)

  @impl true
  def handle_call(:snapshot, _, s), do: {:reply, view(s), s}

  def handle_call(:recover_capture, _, %{readiness: "ready"} = s) do
    if critical_alive?(s) do
      Capture.recover(s.run_id, baseline(s))
    end

    {:reply, :ok, s}
  catch
    :exit, _ -> {:reply, {:error, :probe_unavailable}, s}
  end

  def handle_call(:recover_capture, _, s), do: {:reply, {:error, :run_unavailable}, s}

  def handle_call({:command, request}, _, s) do
    {result, next} = execute(request, s)

    context =
      next
      |> Map.take([:run_id, :readiness])
      |> Map.put(:observed_at_ms, System.system_time(:millisecond))

    {:reply, {result, context}, next}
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
      :ok ->
        case secondary_target(name, args, request) do
          {:ok, secondary} -> execute_validated(id, name, target, args, pid, secondary, s)
          {:error, reason} -> reject_intent(s, reason)
        end

      {:error, reason} ->
        reject_intent(s, reason)
    end
  end

  defp execute(_, s), do: reject_intent(s, :invalid_request)

  # Rejected input is not an owner effect. Never retain arbitrary request bytes
  # or attach a foreign run/target to the active run's evidence.
  defp reject_intent(s, reason) do
    record = %{reason: to_string(reason), rejected_at_ms: System.system_time(:millisecond)}
    next = %{s | rejections: Enum.take([record | s.rejections], 32)}
    report(next, "command_intent_rejected", record)
    {{:error, reason}, next}
  end

  defp validate_request(request, target, pid, s) do
    %{
      "command_id" => id,
      "expected_context" => context,
      "target" => %{"expected_incarnation_id" => incarnation},
      "name" => name,
      "args" => args
    } = request

    capability = find_capability(name, target)

    cond do
      not valid_command_id?(id) ->
        {:error, :invalid_request}

      is_nil(capability) ->
        {:error, :unsupported_command}

      not current_context?(context, s.run_id) ->
        {:error, :stale_context}

      not current_incarnation?(pid, incarnation) ->
        {:error, :stale_incarnation}

      duplicate_command?(s, id) ->
        {:error, :duplicate_command}

      command_history_full?(s, name) ->
        {:error, :command_history_full}

      true ->
        validate_command_args(args, capability, request)
    end
  end

  defp validate_command_args(args, capability, request) do
    cond do
      not valid_args?(args, capability["args"]) -> {:error, :invalid_arguments}
      confirmation_missing?(capability, request) -> {:error, :confirmation_required}
      true -> :ok
    end
  end

  defp command_history_full?(_, "reset_lab"), do: false
  defp command_history_full?(s, _), do: MapSet.size(s.command_ids) >= 2_048

  defp find_capability(name, target) do
    Enum.find(
      Descriptor.document()["capabilities"],
      &(&1["id"] == name and target in &1["targets"])
    )
  end

  defp valid_command_id?(id), do: String.valid?(id) and not String.contains?(id, <<0>>)
  defp duplicate_command?(s, id), do: MapSet.member?(s.command_ids, id)

  # Resolve the secondary physical owner before the first permit or Store mutation.
  defp secondary_target("transfer_authority", %{"worker_id" => worker}, request) do
    pid = target_pid("lab.worker-" <> worker)

    if current_incarnation?(pid, request["expected_worker_incarnation_id"]),
      do: {:ok, pid},
      else: {:error, :stale_incarnation}
  end

  defp secondary_target(_, _, _), do: {:ok, nil}

  defp current_context?(context, run_id),
    do:
      context["vm_id"] == Observe.vm_id() and
        context["descriptor_revision"] == Descriptor.revision() and context["run_id"] == run_id

  defp current_incarnation?(pid, incarnation),
    do: is_pid(pid) and incarnation == Observe.incarnation(pid)

  defp confirmation_missing?(capability, request),
    do: capability["confirmation"] and request["confirmed"] != true

  defp execute_validated(id, name, target, args, pid, secondary, s) do
    cond do
      s.script && s.script.status == "running" && name not in ["cancel_scenario", "reset_lab"] ->
        reject_intent(s, :scenario_active)

      name != "reset_lab" and s.readiness != "ready" ->
        reject_intent(s, :reset_required)

      name != "reset_lab" and not critical_alive?(s) ->
        reject_intent(block(s), :run_unavailable)

      true ->
        record_command(id, name, target, args, pid, secondary, s)
    end
  end

  defp record_command(id, name, target, args, pid, secondary, s) do
    intent = %{
      command_id: id,
      name: name,
      target: target,
      target_incarnation_id: Observe.incarnation(pid),
      args: args,
      run_id: s.run_id,
      requested_at_ms: System.system_time(:millisecond)
    }

    requested = report(s, "command_requested", intent)

    accepted =
      report(s, "command_accepted", intent,
        parents: if(is_binary(requested), do: [requested], else: [])
      )

    {outcome, next} =
      if name == "transfer_authority" do
        grant(s, args["job_id"], args["worker_id"], secondary)
      else
        dispatch(name, target, args, s, pid)
      end

    {status, detail} = command_ack(outcome)

    record =
      Map.merge(intent, %{
        status: status,
        detail: detail,
        resulting_run_id: next.run_id,
        owner_expectation: owner_expectation(name, args, s, next, outcome),
        acknowledged_at_ms: System.system_time(:millisecond),
        evidence_refs:
          if(s.run_id == next.run_id,
            do: Enum.filter([requested, accepted], &is_binary/1),
            else: []
          )
      })

    next = %{
      next
      | commands: Enum.take([record | next.commands], 32),
        command_ids: MapSet.put(next.command_ids, id)
    }

    ack =
      report(next, "command_" <> status, record,
        parents: if(s.run_id == next.run_id and is_binary(accepted), do: [accepted], else: [])
      )

    next =
      if readback_allowed?(outcome, name),
        do: observe_command(next, record, args, pid, secondary, ack),
        else: next

    {outcome, next}
  end

  # The sampler, not this callback, later reads Controller-owned commands.
  # Retain a bounded identity expectation so a later sample can match the
  # specific accepted operation instead of treating arbitrary state as its result.
  defp readback_allowed?(:ok, _), do: true
  defp readback_allowed?({:error, :held_exceeds_capacity}, "set_capacity"), do: true
  defp readback_allowed?({:error, :still_unknown}, "reconcile"), do: true
  defp readback_allowed?({:error, :stale_or_missing_grant}, "dispatch_granted"), do: true
  defp readback_allowed?({:error, :not_held}, "release_held_request"), do: true

  defp readback_allowed?({:error, :capacity}, name)
       when name in ["transfer_authority", "retry_authorized"],
       do: true

  defp readback_allowed?({:error, reason}, "restart_sink")
       when reason in [:reset_required, :quiescent_barrier_required],
       do: true

  defp readback_allowed?({:error, :terminal_attempt_required}, "retry_authorized"), do: true
  defp readback_allowed?(_, _), do: false

  defp owner_expectation("submit_job", %{"job_id" => job, "payload" => payload}, _, _, :ok),
    do: %{kind: "jobs", jobs: [%{job_id: job, payload: payload}]}

  defp owner_expectation("surge_load", _, before, after_state, :ok) do
    jobs = Map.drop(after_state.jobs, Map.keys(before.jobs))
    %{kind: "jobs", jobs: Enum.map(Map.values(jobs), &Map.take(&1, [:job_id, :payload]))}
  end

  defp owner_expectation(name, _, _, next, :ok)
       when name in ["run_scenario", "cancel_scenario"] do
    %{kind: "script", token: next.script.token, id: next.script.id, status: next.script.status}
  end

  defp owner_expectation("submit_job", %{"job_id" => job}, _, _, {:error, :duplicate_or_full}),
    do: %{kind: "queue_rejection", job_id: job, count: 1}

  defp owner_expectation("surge_load", %{"count" => count}, _, _, {:error, :queue_full}),
    do: %{kind: "queue_rejection", count: count}

  defp owner_expectation(_, _, _, _, _), do: nil

  # Independent read-back of the actual owner is distinct from the command
  # acknowledgement. This does not assert a write or any later domain effect.
  defp observe_command(s, record, args, pid, secondary, ack) do
    case readback(s, record, args, pid, secondary) do
      {:ok, domain, observation} ->
        event =
          report(
            s,
            "command_owner_observed",
            %{
              command_id: record.command_id,
              domain_outcome: domain,
              observation: observation
            },
            parents: Enum.filter([ack], &is_binary/1)
          )

        if is_binary(event) do
          observed =
            Map.merge(record, %{
              status: if(record.status == "rejected", do: "rejected", else: "observed"),
              domain_outcome: domain,
              observed_at_ms: System.system_time(:millisecond),
              evidence_refs: record.evidence_refs ++ Enum.filter([ack, event], &is_binary/1)
            })

          next = %{s | commands: [observed | tl(s.commands)]}
          report(next, "command_observed", observed, parents: [event])
          next
        else
          s
        end

      _ ->
        s
    end
  catch
    :exit, _ -> s
  end

  defp readback(s, %{status: "rejected", name: "release_held_request"}, args, pid, _) do
    case command_observation(s, "release_held_request", args, pid, nil) do
      {:ok, _, observation} -> {:ok, "held_request_absence_observed", observation}
      other -> other
    end
  end

  defp readback(s, %{status: "rejected", name: "reconcile"}, %{"job_id" => job}, pid, _) do
    case Worker.snapshot(pid) do
      %{run_id: run, phase: :unknown, grant: %{scope: ^job}} = worker when run == s.run_id ->
        {:ok, "uncertainty_still_observed",
         %{
           worker: worker,
           incarnation_id: Observe.incarnation(pid),
           limitation: "Not effect absence"
         }}

      _ ->
        :unavailable
    end
  end

  defp readback(s, %{status: "rejected", name: "dispatch_granted"}, %{"job_id" => job}, pid, _) do
    store_pid = monitored_pid(s, Store)

    with %{run_id: run} = worker <- Worker.snapshot(pid),
         %{run_id: ^run} = store <- Store.snapshot(store_pid),
         true <- run == s.run_id do
      {:ok, "dispatch_precondition_readback",
       %{
         worker: worker,
         authority: store.records[job],
         store_incarnation: Observe.incarnation(store_pid),
         incarnation_id: Observe.incarnation(pid),
         limitation: "Point observations after rejected intent"
       }}
    else
      _ -> :unavailable
    end
  end

  defp readback(s, %{status: "rejected", detail: "capacity"}, _, _, _) do
    pool_pid = monitored_pid(s, Pool)

    with %{run_id: run, capacity: cap, held_count: held} = pool <- Pool.snapshot(pool_pid),
         true <- run == s.run_id and held >= cap do
      {:ok, "permit_capacity_observed",
       %{pool: pool, incarnation_id: Observe.incarnation(pool_pid)}}
    else
      _ -> :unavailable
    end
  end

  defp readback(s, %{status: "rejected", detail: "terminal_attempt_required"}, _, pid, _) do
    with %{run_id: run, phase: phase} = worker <- Worker.snapshot(pid),
         true <- run == s.run_id and phase not in [:done, :rejected] do
      {:ok, "retry_precondition_observed",
       %{worker: worker, incarnation_id: Observe.incarnation(pid)}}
    else
      _ -> :unavailable
    end
  end

  defp readback(
         s,
         %{status: "rejected", name: "restart_sink", detail: "reset_required"},
         _,
         old,
         _
       ) do
    if s.readiness == "blocked" and is_nil(Process.whereis(Store)) and
         is_nil(Process.whereis(Channel)) and not Process.alive?(old) do
      {:ok, "blocked_run_owners_absent",
       %{
         previous_incarnation_id: Observe.incarnation(old),
         store_present: false,
         channel_present: false,
         limitation: "Teardown does not establish recovery of old effects; reset required"
       }}
    else
      :unavailable
    end
  end

  defp readback(
         s,
         %{status: "rejected", name: "restart_sink", detail: "quiescent_barrier_required"},
         _,
         _,
         _
       ) do
    with %{run_id: run} = pool <- Pool.snapshot(),
         %{run_id: ^run} = channel <- Channel.snapshot(),
         true <- run == s.run_id,
         true <- pool.held_count > 0 or channel.pending_count > 0 or channel.held != [] do
      {:ok, "nonquiescent_owners_observed", %{pool: pool, channel: channel}}
    else
      _ -> :unavailable
    end
  end

  defp readback(s, record, args, pid, secondary),
    do: command_observation(s, record.name, args, pid, secondary)

  defp command_observation(s, "set_capacity", %{"value" => value}, pid, _) do
    case Pool.snapshot(pid) do
      %{run_id: run, held_count: held} = pool when run == s.run_id and held > value ->
        {:ok, "capacity_rejection_observed",
         %{pool: pool, requested_capacity: value, incarnation_id: Observe.incarnation(pid)}}

      %{run_id: run, capacity: ^value} = pool when run == s.run_id ->
        {:ok, "capacity_observed", %{pool: pool, incarnation_id: Observe.incarnation(pid)}}

      _ ->
        :unavailable
    end
  end

  defp command_observation(s, "transfer_authority", %{"job_id" => job}, store, worker) do
    pool = Pool.snapshot(monitored_pid(s, Pool))
    authoritative = Store.snapshot(store)
    local = Worker.snapshot(worker)
    owner = Observe.incarnation(worker)

    with %{attempt_id: attempt, payload: payload} <- s.jobs[job],
         %{attempt_id: ^attempt, owner_incarnation: ^owner, payload: ^payload} = authority <-
           authoritative.records[job],
         true <-
           pool.run_id == s.run_id and authoritative.run_id == s.run_id and
             local.run_id == s.run_id,
         true <- local.phase == :admitted and local.grant == authority,
         true <-
           Enum.any?(pool.attempts, &(&1.attempt_id == attempt and &1.owner_incarnation == owner)) do
      {:ok, "authority_and_permit_observed",
       %{
         authority: authority,
         record_version: authoritative.record_version,
         store_incarnation: Observe.incarnation(store),
         pool: pool,
         worker_incarnation: owner,
         worker_phase: local.phase
       }}
    else
      _ -> :unavailable
    end
  end

  defp command_observation(s, name, %{"worker_id" => worker}, pid, _)
       when name in ["hold_next_request", "drop_next_reply"] do
    rule = if name == "hold_next_request", do: :hold, else: :drop

    with true <- pid == Process.whereis(Channel),
         %{run_id: run, rules: rules} <- Channel.snapshot(pid),
         true <- run == s.run_id and rules[rule] == worker do
      {:ok, "rule_observed",
       %{rule: rule, worker_id: worker, incarnation_id: Observe.incarnation(pid)}}
    else
      _ -> :unavailable
    end
  end

  defp command_observation(s, "release_held_request", %{"message_id" => id}, pid, _) do
    with true <- pid == Process.whereis(Channel),
         %{run_id: run, held: held, pending: pending} <- Channel.snapshot(pid),
         true <- run == s.run_id and not Enum.any?(held, &(&1.message_id == id)) do
      {:ok, "no_longer_held_observed",
       %{
         message_id: id,
         still_pending: Enum.any?(pending, &(&1.message_id == id)),
         incarnation_id: Observe.incarnation(pid),
         limitation: "Not proof of Store delivery"
       }}
    else
      _ -> :unavailable
    end
  end

  defp command_observation(s, name, %{"job_id" => job}, pid, _)
       when name in ["dispatch_granted", "retry_authorized", "reconcile"] do
    with %{run_id: run, grant: %{scope: ^job, attempt_id: attempt} = grant} = local <-
           Worker.snapshot(pid),
         true <- run == s.run_id and grant.owner_incarnation == Observe.incarnation(pid),
         true <- name == "reconcile" or get_in(s.jobs, [job, :attempt_id]) == attempt,
         true <- local.phase in [:running, :unknown, :done, :rejected],
         true <- name != "reconcile" or local.phase == :done do
      {:ok, "worker_state_observed",
       %{
         worker: Map.take(local, [:phase, :message_id, :result]),
         grant: grant,
         incarnation_id: Observe.incarnation(pid),
         effect_readback: effect_readback(s, job, grant, local.phase),
         limitation:
           "Worker belief is not effect proof; only a matching Store readback is independent"
       }}
    else
      _ -> :unavailable
    end
  end

  defp command_observation(_s, name, _, pid, _)
       when name in ["pause_worker", "resume_worker"] do
    case Self.system_status(pid) do
      status when status in [:running, :suspended] ->
        if (name == "pause_worker" and status == :suspended) or
             (name == "resume_worker" and status == :running) do
          {:ok, "runtime_status_observed",
           %{status: status, incarnation_id: Observe.incarnation(pid)}}
        else
          :unavailable
        end

      _ ->
        :unavailable
    end
  end

  defp command_observation(_s, "crash_worker", _, pid, _) do
    if Process.alive?(pid),
      do: :unavailable,
      else: {:ok, "old_owner_absent", %{incarnation_id: Observe.incarnation(pid), alive: false}}
  end

  defp command_observation(s, "reset_lab", _, _, _) do
    with true <- critical_alive?(s),
         %{run_id: run, write_gate: "open", record_version: 0, commit_count: 0} <-
           Store.snapshot(),
         %{run_id: ^run, held_count: 0} <- Pool.snapshot(),
         %{run_id: ^run, pending_count: 0, held: [], blocked: false} <- Channel.snapshot(),
         %{run_id: ^run, status: "recording", epoch: epoch} <- Capture.head(),
         true <- run == s.run_id do
      {:ok, "fresh_owners_observed",
       %{
         run_id: run,
         epoch: epoch,
         run_incarnation: Observe.incarnation(s.run_pid),
         store_incarnation: Observe.incarnation(Process.whereis(Store))
       }}
    else
      _ -> :unavailable
    end
  end

  defp command_observation(s, "restart_sink", _, old, _) do
    replacement = Process.whereis(Store)

    with true <- is_pid(replacement) and replacement != old and critical_alive?(s),
         %{run_id: run, write_gate: "open", profile: "synced-file"} = store <-
           Store.snapshot(replacement),
         true <- run == s.run_id,
         {:ok, file} <- Storage.read(s.storage, run),
         true <- Map.drop(store, [:profile, :write_gate]) == file do
      {:ok, "replacement_readback_observed",
       %{
         incarnation_id: Observe.incarnation(replacement),
         previous_incarnation_id: Observe.incarnation(old),
         record_version: store.record_version
       }}
    else
      _ -> :unavailable
    end
  end

  defp command_observation(_, _, _, _, _), do: :unavailable

  defp effect_readback(s, job, grant, :done) do
    store = monitored_pid(s, Store)

    with %{run_id: run, records: records, record_version: version} <- Store.snapshot(store),
         true <- run == s.run_id,
         %{effect: effect} when is_map(effect) <- records[job],
         true <- Worker.matching_reply?(:duplicate_reused, effect, grant) do
      %{effect: effect, record_version: version, incarnation_id: Observe.incarnation(store)}
    else
      _ -> nil
    end
  catch
    :exit, _ -> nil
  end

  defp effect_readback(_, _, _, _), do: nil

  defp command_ack(:ok),
    do: {"acknowledged", "accepted operation completed; inspect owner evidence"}

  defp command_ack({:error, :outcome_unknown}), do: {"unknown", "outcome_unknown"}
  defp command_ack({:error, reason}), do: {"rejected", to_string(reason)}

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
    dispatch_owner(name, target, args, s, pid)
  catch
    :exit, _ -> {{:error, :outcome_unknown}, after_dispatch_exit(name, s)}
  end

  defp after_dispatch_exit(name, s) do
    cond do
      name in ["reset_lab", "restart_sink"] ->
        block(s)

      name in [
        "retry_authorized",
        "dispatch_granted",
        "pause_worker",
        "resume_worker",
        "set_capacity",
        "hold_next_request",
        "drop_next_reply",
        "release_held_request"
      ] ->
        uncertain_grant(s)

      true ->
        s
    end
  end

  defp dispatch_owner(name, target, args, s, pid) do
    cond do
      name in ["pause_worker", "resume_worker", "crash_worker"] ->
        worker_control(name, target, s, pid)

      name == "restart_sink" ->
        restart_store(s, pid)

      name == "set_capacity" ->
        {Pool.resize(pid, s.run_id, args["value"]), s}

      name in ["hold_next_request", "drop_next_reply"] ->
        rule = if name == "hold_next_request", do: :hold, else: :drop
        {Channel.rule(pid, s.run_id, rule, args["worker_id"]), s}

      name == "release_held_request" ->
        {Channel.release(pid, s.run_id, args["message_id"]), s}

      name in ["dispatch_granted", "retry_authorized", "reconcile"] ->
        worker_command(name, target, args, s, pid)

      true ->
        do_dispatch(name, target, args, s)
    end
  end

  defp baseline(s) do
    Map.new(
      [
        {"lab.controller", self(), view(s)},
        {"lab.pool", Process.whereis(Pool), Pool.snapshot()},
        {"lab.store", Process.whereis(Store), Store.snapshot()},
        {"lab.channel", Process.whereis(Channel), Channel.snapshot()},
        {"lab.worker-a", Process.whereis(Worker.name("a")), safe_worker(s, "a")},
        {"lab.worker-b", Process.whereis(Worker.name("b")), safe_worker(s, "b")}
      ],
      fn {role, owner, state} ->
        {role, %{incarnation_id: if(is_pid(owner), do: Observe.incarnation(owner)), state: state}}
      end
    )
  end

  defp safe_worker(s, worker) do
    pid = Process.whereis(Worker.name(worker))

    if is_pid(pid) and s.paused["lab.worker-" <> worker] != Observe.incarnation(pid),
      do: Worker.snapshot(pid),
      else: nil
  catch
    :exit, _ -> nil
  end

  defp do_dispatch("reset_lab", _, %{"profile" => profile}, s) do
    s = stop_run(s)
    if s.run_pid, do: exit(:old_run_still_present)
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
          command_ids: MapSet.new(),
          rejections: [],
          monitors: monitors,
          profile: profile,
          storage: path,
          script: nil
      }

      try do
        :ok = Store.gate(true)
        :ok = Channel.open(monitored_pid(next, Channel), run)

        :ok = Capture.reset(run, baseline(next))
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
      report(s, "queue_rejected", %{
        requested_count: count,
        reason: "queue_full",
        queued_count: pending_count(s),
        job_count: map_size(s.jobs),
        guard_id: "queue-capacity"
      })

      {{:error, :queue_full}, s}
    end
  end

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
      dispatch_after_grant(pid, job, next)
    else
      {{:error, _} = error, next} -> {error, next}
      _ -> {{:error, :terminal_attempt_required}, s}
    end
  end

  defp worker_command("dispatch_granted", _, %{"job_id" => job}, s, pid) do
    with %{phase: :admitted, grant: grant} <- Worker.snapshot(pid),
         %{attempt_id: attempt, epoch: epoch, owner_incarnation: owner} <-
           Store.snapshot(monitored_pid(s, Store)).records[job],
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

  # A dispatch timeout after a successful new grant must not revert Controller
  # state to the previous attempt. Retain the new identity and block mutations.
  defp dispatch_after_grant(pid, job, s) do
    {lost_ack(:retry_dispatch, Worker.dispatch(pid, job)), s}
  catch
    :exit, _ -> {{:error, :outcome_unknown}, uncertain_grant(s)}
  end

  defp worker_control(name, target, s, pid) do
    inc = Observe.incarnation(pid)

    case name do
      "pause_worker" ->
        :ok = :sys.suspend(pid, 500)
        next = %{s | paused: Map.put(s.paused, target, inc)}

        report(next, "worker_suspended", %{target: target, incarnation_id: inc},
          edge: "lab.controller:calls:" <> target
        )

        {:ok, next}

      "resume_worker" ->
        :ok = :sys.resume(pid, 500)
        next = %{s | paused: Map.delete(s.paused, target)}

        report(next, "worker_resumed", %{target: target, incarnation_id: inc},
          edge: "lab.controller:calls:" <> target
        )

        {:ok, next}

      "crash_worker" ->
        ref = Process.monitor(pid)
        Process.exit(pid, :kill)

        receive do
          {:DOWN, ^ref, :process, ^pid, _} ->
            next = %{s | paused: Map.delete(s.paused, target)}

            report(next, "worker_down", %{target: target, incarnation_id: inc},
              edge: "lab.controller:calls:" <> target
            )

            {:ok, next}
        after
          500 ->
            Process.demonitor(ref, [:flush])
            {{:error, :outcome_unknown}, uncertain_grant(s)}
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
      reason = if Map.has_key?(s.jobs, job), do: "duplicate_job", else: "queue_full"

      report(s, "queue_rejected", %{
        job_id: job,
        requested_count: 1,
        reason: reason,
        queued_count: pending_count(s),
        job_count: map_size(s.jobs),
        guard_id: "queue-capacity"
      })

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
      pool = monitored_pid(s, Pool)
      store = monitored_pid(s, Store)

      case lost_ack(:acquire, Pool.acquire(pool, s.run_id, attempt, pid)) do
        :ok ->
          activate_grant(s, job, worker, pid, attempt, payload, pool, store)

        error ->
          {error, s}
      end
    else
      _ -> {{:error, :worker_or_job_unavailable}, s}
    end
  catch
    :exit, _ -> {{:error, :outcome_unknown}, uncertain_grant(s)}
  end

  defp uncertain_grant(s) do
    next = %{s | readiness: "blocked"}
    report(next, "run_blocked", %{reason: "Uncertain owner mutation; reset required"})
    next
  end

  defp monitored_pid(s, name) do
    pid =
      Enum.find_value(s.monitors, fn
        {_, {^name, pid}} -> pid
        _ -> nil
      end)

    case pid do
      pid when is_pid(pid) -> pid
      _ -> exit(:owner_unavailable)
    end
  end

  # Test-only fixed acknowledgement-loss seam: the real owner call has already
  # returned, but the coordinator treats the outcome as ambiguous. No browser
  # operation or production configuration exposes this seam.
  if @test_faults do
    defp lost_ack(step, reply) do
      if Application.get_env(:tax, :lab_test_lost_ack) == step,
        do: exit(:injected_lost_ack),
        else: reply
    end
  else
    defp lost_ack(_step, reply), do: reply
  end

  defp activate_grant(s, job, worker, pid, attempt, payload, pool, store) do
    old = Store.snapshot(store).records[job]
    epoch = if old, do: old.epoch, else: 0

    activation =
      Store.activate(store, s.run_id, job, epoch, attempt, Observe.incarnation(pid), payload)

    case lost_ack(:activate, activation) do
      {:ok, record} ->
        complete_grant(s, job, worker, pid, attempt, record, pool)

      error ->
        Pool.release(pool, s.run_id, attempt, pid)
        {error, s}
    end
  end

  defp complete_grant(s, job, worker, pid, attempt, record, pool) do
    case lost_ack(:grant, Worker.grant(pid, s.run_id, record)) do
      :ok ->
        next =
          update_in(
            s.jobs[job],
            &Map.merge(&1, %{status: "admitted", attempt_id: attempt, worker_id: worker})
          )

        report(next, "job_admitted", %{job_id: job, worker_id: worker, attempt_id: attempt})
        {:ok, next}

      {:error, _} ->
        # A definitive refusal permits release, but never rolls back activation.
        Pool.release(pool, s.run_id, attempt, pid)
        {{:error, :outcome_unknown}, uncertain_grant(s)}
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
    report(
      s,
      "store_restart_expected",
      %{incarnation_id: Observe.incarnation(old), record_version: before.record_version},
      edge: "lab.controller:calls:lab.sink"
    )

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
    replacement_sample = Store.snapshot(replacement)
    after_state = Map.drop(replacement_sample, [:profile, :write_gate])

    next = %{
      s
      | monitors:
          s.monitors
          |> Map.delete(ref)
          |> Map.put(Process.monitor(replacement), {Store, replacement})
    }

    file = if s.profile == "synced-file", do: Storage.read(s.storage, s.run_id)

    if s.profile == "synced-file" and after_state == before and file == {:ok, before} do
      :ok = Channel.attach_store(replacement)
      :ok = Store.gate(true)

      report(
        next,
        "store_reopened",
        %{
          incarnation_id: Observe.incarnation(replacement),
          record_version: after_state.record_version,
          independent_match: true,
          previous_incarnation: Observe.incarnation(old),
          before: before,
          after: after_state,
          file: elem(file, 1)
        },
        edge: "lab.controller:calls:lab.sink"
      )

      {:ok, next}
    else
      report(
        next,
        "store_replacement_blocked",
        %{
          incarnation_id: Observe.incarnation(replacement),
          record_version: after_state.record_version,
          previous_version: before.record_version,
          previous_incarnation: Observe.incarnation(old),
          profile: s.profile,
          before: before,
          after: after_state,
          write_gate: replacement_sample.write_gate,
          channel_blocked: Channel.snapshot().blocked
        },
        edge: "lab.controller:calls:lab.sink"
      )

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

    %{s | run_pid: Process.whereis(RunSupervisor), monitors: %{}, readiness: "reset_required"}
  end

  defp block(s) do
    next = %{
      stop_run(s)
      | readiness: "blocked",
        script:
          if(s.script && s.script.status == "running",
            do: %{s.script | status: "failed", reason: "Run blocked"},
            else: s.script
          )
    }

    report(next, "run_blocked", %{reason: "critical owner lost; in-flight outcome may be unknown"})

    next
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
      s.readiness != "ready" ->
        scenario_failed(s, "Run blocked; reset required")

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

  defp scenario_action(s, {:conflict, variant}) do
    previous = Scenarios.conflict(variant)
    next = put_in(s.script.previous, previous)
    advance(next, %{probe: variant, message_id: previous.message_id})
  end

  defp scenario_action(s, :reset_probe) do
    old_run = s.run_id
    old_worker = target_pid("lab.worker-a")
    old_pool = target_pid("lab.pool")

    stale = %{
      "schema_version" => "1.0.0",
      "command_id" => Observe.run_id(),
      "expected_context" => %{
        "vm_id" => Observe.vm_id(),
        "descriptor_revision" => Descriptor.revision(),
        "run_id" => old_run
      },
      "target" => %{
        "logical_id" => "lab.pool",
        "expected_incarnation_id" => Observe.incarnation(old_pool)
      },
      "name" => "set_capacity",
      "args" => %{"value" => 1}
    }

    case do_dispatch("reset_lab", "lab.controller", %{"profile" => s.profile}, s) do
      {:ok, next} ->
        {rejection, next} = execute(stale, next)

        next = %{next | script: s.script}

        if clean_reset?(next, old_run, old_worker, old_pool, rejection),
          do:
            advance(next, %{
              previous_run: old_run,
              current_run: next.run_id,
              stale_request: "rejected",
              clean: true
            }),
          else: scenario_failed(next, "Reset did not establish clean independent baseline")

      {_, next} ->
        scenario_failed(%{next | script: s.script}, "Reset failed")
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

  defp clean_reset?(next, old_run, old_worker, old_pool, rejection) do
    next.run_id != old_run and not Process.alive?(old_worker) and not Process.alive?(old_pool) and
      Pool.snapshot().held_count == 0 and Store.snapshot().commit_count == 0 and
      Channel.snapshot().held == [] and rejection == {:error, :stale_context}
  end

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
      %{attempt_id: ^attempt, worker_id: worker} ->
        next = put_in(s.jobs[job].status, to_string(phase))

        report(next, "job_terminal_reported", %{job_id: job, attempt_id: attempt, phase: phase},
          edge: "lab.worker-#{worker}:messages:lab.controller"
        )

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
