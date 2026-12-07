defmodule Tax.Atlas.Evidence do
  @moduledoc "Scoped checks of retained observations, never a proof of all executions."
  alias Tax.Atlas.{Capture, Descriptor}
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.Observe

  @laws [
    {"L1", "Pool capacity and unique permits"},
    {"L2", "Activated epochs increase by one per scope"},
    {"L3", "Exact authority at a new effect"},
    {"L4", "At most one new effect per operation key"},
    {"L5", "Successful worker has matching effect evidence"},
    {"L6", "Conflicting payload cannot overwrite"},
    {"L7", "Acknowledged supported Store replacement preserves records"}
  ]

  def project(capture, instances, position \\ nil)

  def project(nil, _instances, _position),
    do: %{
      laws:
        Enum.map(@laws, fn {id, label} ->
          result(id, label, nil, [], "unknown", "No matching capture")
        end),
      owner_reports: %{},
      evidence: [],
      edge_activity: [],
      command_readbacks: [],
      lifecycle: [],
      incarnation_positions: []
    }

  def project(capture, instances, position) do
    pos = position || capture.head

    case Capture.frame_at(capture, capture.run_id, capture.epoch, pos) do
      {:ok, prefix} ->
        # Replay ignores supplied live samples, using only separately retained
        # matching independent point observations at this exact position.
        instances = if is_nil(position), do: instances, else: prefix.independent_samples

        context = %{
          vm_id: Observe.vm_id(),
          descriptor_revision: Descriptor.revision(),
          catalog_revision: Catalog.revision(),
          run_id: capture.run_id,
          journal_epoch: capture.epoch,
          position: pos
        }

        complete = complete?(capture, prefix.events, pos)

        laws =
          Enum.map(@laws, fn {id, label} ->
            {status, refs, explanation} = check(id, prefix, capture, instances, complete)
            result(id, label, context, refs, status, explanation)
          end)

        %{
          laws: laws,
          owner_reports: prefix.states,
          lifecycle: prefix.lifecycle,
          incarnation_positions: prefix.incarnation_positions,
          command_readbacks:
            command_readbacks(prefix, instances, context) ++
              command_owner_outcomes(prefix.events, context) ++
              command_event_outcomes(prefix.events, context),
          evidence: sample_evidence(instances, prefix, context, position),
          edge_activity:
            prefix.events
            |> Enum.filter(&is_binary(&1.edge_id))
            |> Enum.take(-64)
            |> Enum.map(
              &Map.take(&1, [
                :edge_id,
                :declared_boundary,
                :role,
                :causal_parents,
                :missing_parents,
                :source_anchor_ids,
                :event_id,
                :kind,
                :capture_pos,
                :fields,
                :producer_ref,
                :subject_ref,
                :observer_ref,
                :message_id,
                :correlation_id,
                :authority_scope,
                :job_id,
                :attempt_id,
                :epoch,
                :operation_key,
                :observed_at_ms
              ])
            )
        }

      _ ->
        project(nil, instances)
    end
  end

  defp sample_evidence(instances, prefix, context, position) do
    instances
    |> Enum.filter(fn {role, sample} ->
      String.starts_with?(role, "lab.") and is_map(sample.state) and
        sample.state[:run_id] == context.run_id
    end)
    |> Enum.map(fn {role, sample} ->
      %{
        id: "sample:#{role}:#{sample.incarnation_id}:#{sample.sample_at_ms}",
        subject: role,
        subject_ref: %{
          logical_id: role,
          physical_instance_id: sample.physical_instance_id,
          incarnation_id: sample.incarnation_id
        },
        observer: "shared read-only sampler",
        kind: "owner_snapshot",
        scope_keys: Map.take(sample.state, [:run_id, :record_version, :worker_id]),
        incarnation_id: sample.incarnation_id,
        observed_at_ms: sample.sample_at_ms,
        record_version: sample.state[:record_version],
        provenance:
          if(is_nil(position),
            do: "independent_sample",
            else: "retained_independent_sample"
          ),
        quality: sample.quality,
        scope: context,
        matches_retained_state:
          get_in(prefix.states, [role, :incarnation_id]) == sample.incarnation_id and
            get_in(prefix.states, [role, :state]) == sample.state
      }
    end)
  end

  # Readbacks are recorded after acknowledgement and are scoped to the
  # exact command. They are not inferred from the command status string.
  defp command_owner_outcomes(events, scope) do
    events
    |> Enum.filter(&(&1.kind == "command_owner_observed"))
    |> Enum.take(-32)
    |> Enum.map(fn event ->
      %{
        command_id: event.command_id,
        domain_outcome: event.fields.domain_outcome,
        scope: scope,
        evidence_kind: "independent_owner_readback",
        observed_at_ms: event.observed_at_ms,
        subject_incarnation_id: event.fields.observation[:incarnation_id],
        evidence_refs: [event.event_id],
        observation: event.fields.observation
      }
    end)
  end

  # A command's immediate readback can precede the domain result. Join only
  # matching attempt AND message identities after that command's acceptance.
  # Reuse can legitimately return an effect created by a different attempt.
  defp command_event_outcomes(events, scope) do
    accepted =
      events
      |> Enum.filter(&(&1.kind == "command_accepted" and is_binary(&1[:command_id])))
      |> Map.new(&{&1.command_id, &1})

    events
    |> Enum.filter(&(&1.kind == "command_owner_observed"))
    |> Enum.flat_map(fn event ->
      later_owner_outcomes(events, accepted[event[:command_id]], event, scope)
    end)
    |> Enum.take(-64)
  end

  defp later_owner_outcomes(
         events,
         %{fields: %{name: name}} = command,
         %{
           fields: %{
             domain_outcome: "worker_state_observed",
             observation: %{
               grant: %{attempt_id: attempt},
               worker: %{message_id: message},
               incarnation_id: inc
             }
           }
         },
         scope
       )
       when name in ["dispatch_granted", "retry_authorized", "reconcile"] and is_binary(message),
       do: matching_command_events(events, command, attempt, message, inc, scope)

  defp later_owner_outcomes(
         events,
         %{fields: %{name: "release_held_request"}} = command,
         %{
           fields: %{
             domain_outcome: "no_longer_held_observed",
             observation: %{message_id: message}
           }
         },
         scope
       ),
       do: release_command_events(events, command, message, scope)

  defp later_owner_outcomes(
         events,
         %{fields: %{name: "restart_sink", target_incarnation_id: old}} = command,
         %{
           capture_pos: observed_at,
           fields: %{
             domain_outcome: "blocked_run_owners_absent",
             observation: %{previous_incarnation_id: old}
           }
         },
         scope
       ) do
    events
    |> Enum.filter(fn event ->
      event.capture_pos > command.capture_pos and event.capture_pos < observed_at and
        event.kind == "store_replacement_blocked" and event.fields[:previous_incarnation] == old
    end)
    |> Enum.map(&command_event_outcome(command, &1, scope))
  end

  defp later_owner_outcomes(_, _, _, _), do: []

  defp matching_command_events(events, command, attempt, message, inc, scope) do
    events
    |> Enum.filter(fn event ->
      event.capture_pos > command.capture_pos and event[:attempt_id] == attempt and
        event[:message_id] == message and
        (event.role == "lab.store" or event.role == "lab.channel" or event.incarnation_id == inc) and
        event.kind in [
          "effect_committed",
          "duplicate_reused",
          "write_rejected",
          "message_dropped",
          "reply_observed",
          "attempt_reconciled",
          "attempt_timeout",
          "outcome_unknown",
          "reconcile_unresolved"
        ]
    end)
    |> Enum.map(&command_event_outcome(command, &1, scope))
  end

  defp release_command_events(events, command, message, scope) do
    events
    |> Enum.filter(fn event ->
      event.capture_pos > command.capture_pos and event[:message_id] == message and
        event.role in ["lab.channel", "lab.store"] and
        event.kind in [
          "message_released",
          "request_forwarded",
          "store_received",
          "effect_committed",
          "duplicate_reused",
          "write_rejected",
          "store_result_received"
        ]
    end)
    |> Enum.map(&command_event_outcome(command, &1, scope))
  end

  defp command_event_outcome(command, event, scope) do
    %{
      command_id: command.command_id,
      domain_outcome: event.kind,
      scope: scope,
      evidence_kind: "correlated_owner_report",
      observed_at_ms: event.observed_at_ms,
      subject_incarnation_id: event.incarnation_id,
      evidence_refs: [command.event_id, event.event_id],
      observation:
        Map.take(event.fields, [
          :outcome,
          :reason,
          :guard_id,
          :result_kind,
          :previous_incarnation,
          :incarnation_id,
          :record_version,
          :previous_version,
          :profile,
          :write_gate,
          :channel_blocked
        ]),
      expectation: %{
        attempt_id: event[:attempt_id],
        message_id: event[:message_id],
        role: event.role
      }
    }
  end

  # Controller's independently sampled state confirms its own queue/script
  # transitions. A later phase may satisfy the same accepted start, but a
  # different script token or run may never satisfy an old command.
  defp command_readbacks(prefix, instances, scope) do
    case instances["lab.controller"] do
      %{
        state: %{run_id: run, commands: commands} = state,
        incarnation_id: inc,
        quality: %{status: "fresh"},
        sample_at_ms: at
      }
      when run == prefix.run_id ->
        command_readbacks_for(commands, state, scope, inc, at)

      _ ->
        []
    end
  end

  defp command_readbacks_for(commands, state, scope, inc, at) do
    for command <- commands,
        command[:resulting_run_id] == state.run_id,
        command[:target_incarnation_id] == inc,
        expectation_matches?(command[:owner_expectation], state) do
      %{
        command_id: command.command_id,
        domain_outcome:
          if(command.owner_expectation.kind == "queue_rejection",
            do: "queue_rejection_condition_observed",
            else: "controller_state_observed"
          ),
        scope: scope,
        evidence_kind: "independent_point_sample",
        observed_at_ms: at,
        subject_incarnation_id: inc,
        evidence_refs: ["sample:lab.controller:#{inc}:#{at}"],
        expectation: command.owner_expectation,
        observation:
          if(command.owner_expectation.kind == "queue_rejection",
            do: %{
              job_count: map_size(state.jobs),
              queued_count: Enum.count(state.jobs, fn {_, j} -> j.status == "queued" end)
            }
          )
      }
    end
  end

  defp expectation_matches?(%{kind: "jobs", jobs: jobs}, state) when jobs != [],
    do: Enum.all?(jobs, fn job -> get_in(state, [:jobs, job.job_id, :payload]) == job.payload end)

  defp expectation_matches?(%{kind: "queue_rejection", count: count} = expected, state) do
    queued = Enum.count(state.jobs, fn {_, job} -> job.status == "queued" end)

    Map.has_key?(state.jobs, expected[:job_id]) or map_size(state.jobs) + count > 32 or
      queued + count > 8
  end

  defp expectation_matches?(%{kind: "script", token: token, id: id, status: status}, state) do
    case state.script do
      %{token: ^token, id: ^id, status: current} ->
        current == status or
          (status == "running" and current in ["completed", "failed", "cancelled"])

      _ ->
        false
    end
  end

  defp expectation_matches?(_, _), do: false

  defp complete?(capture, events, pos) do
    quality = Capture.prefix_quality(capture, events, pos)

    is_nil(quality.discontinuity) and not quality.collector_loss and quality.gap_count == 0 and
      quality.missing_parent_count == 0 and
      (pos < capture.head or (capture.status == "recording" and capture.dropped == 0))
  end

  defp result(id, label, scope, refs, status, explanation),
    do: %{
      law_id: id,
      label: label,
      scope: scope,
      status: status,
      evidence_refs: refs,
      subjects: law_subjects(id),
      method: "Scoped point predicate or retained boundary check",
      assumptions: [
        "Selected run and capture epoch only",
        "Reports are not an atomic cut; missing history is not proof"
      ],
      explanation: explanation
    }

  defp law_subjects("L1"), do: ["lab.pool"]
  defp law_subjects("L5"), do: ["lab.worker-a", "lab.worker-b", "lab.store", "lab.channel"]
  defp law_subjects("L7"), do: ["lab.store", "lab.controller"]
  defp law_subjects(_), do: ["lab.store"]

  defp observation(prefix, instances, role) do
    case instances[role] do
      %{state: state, incarnation_id: inc, quality: %{status: "fresh"}} = sample
      when is_map(state) ->
        if state[:run_id] == prefix_run(prefix) and is_binary(inc) and
             get_in(prefix.states, [role, :incarnation_id]) == inc and
             is_integer(sample.sample_at_ms),
           do:
             {state, ["sample:#{role}:#{inc}:#{sample.sample_at_ms}"], "Independent point sample"},
           else: {nil, [], "Independent sample does not match the selected run and incarnation"}

      _ ->
        if(map_size(instances) == 0,
          do: retained(prefix, role),
          else: {nil, [], "Independent sample unavailable"}
        )
    end
  end

  defp prefix_run(prefix), do: prefix.run_id

  defp retained(prefix, role) do
    case prefix.states[role] do
      %{state: state} = sample when is_map(state) ->
        {state, [Map.get(sample, :event_id, "baseline:" <> role)],
         "Retained owner report or reset baseline"}

      _ ->
        {nil, [], "No matching observation"}
    end
  end

  defp check("L1", prefix, _capture, instances, _complete) do
    {state, refs, origin} = observation(prefix, instances, "lab.pool")

    case state do
      %{capacity: capacity, held_count: count, attempts: attempts} when is_list(attempts) ->
        ids = Enum.map(attempts, & &1.attempt_id)
        owners = Enum.map(attempts, & &1.owner_incarnation)

        valid =
          capacity in 1..4 and count in 0..capacity and count == length(ids) and
            length(Enum.uniq(ids)) == count and length(Enum.uniq(owners)) == count

        verdict(valid, refs, origin <> ": count, capacity and unique attempt/owner identity")

      _ ->
        unknown("Pool state unavailable")
    end
  end

  defp check("L2", prefix, capture, _instances, complete) do
    initial = get_in(capture.baseline, ["lab.store", :state, :records]) || %{}
    activations = events(prefix, "authority_activated")

    {_, invalid} =
      Enum.reduce(activations, {initial, []}, fn event, {records, bad} ->
        next = event.fields
        previous = get_in(records, [next[:scope], :epoch]) || 0

        {Map.put(records, next[:scope], next),
         if(next[:epoch] == previous + 1, do: bad, else: [event | bad])}
      end)

    # A gap can explain a non-adjacent epoch. Never infer a violation across that gap.
    if complete,
      do:
        history_verdict(
          activations,
          invalid,
          true,
          "Consecutive recorded activation epochs from baseline"
        ),
      else: unknown("Activation history is incomplete")
  end

  defp check("L3", prefix, _capture, _instances, complete) do
    commits = events(prefix, "effect_committed")
    checked = Enum.filter(commits, &is_map(get_in(&1, [:fields, :before, :authority])))
    invalid = Enum.reject(checked, &exact_commit?/1)

    history_verdict(
      checked,
      invalid,
      complete and length(checked) == length(commits),
      "Store pre-transition authority, request and post-transition effect; not a universal proof"
    )
  end

  defp check("L4", prefix, capture, instances, complete) do
    commits = events(prefix, "effect_committed")
    keys = Enum.map(commits, &get_in(&1, [:fields, :request, :operation_key]))
    {store, refs, origin} = observation(prefix, instances, "lab.store")
    initial_count = get_in(capture.baseline, ["lab.store", :state, :commit_count])
    recorded_count = get_in(prefix.states, ["lab.store", :state, :commit_count])

    if missing_commit_evidence?(keys, initial_count, recorded_count) do
      unknown("Missing operation identity or counter")
    else
      cond do
        length(keys) != length(Enum.uniq(keys)) ->
          verdict(false, ids(commits), "Repeated committed operation in retained records")

        not complete ->
          unknown("Incomplete effect history")

        recorded_count != initial_count + length(commits) ->
          verdict(
            false,
            ids(commits),
            "Recorded commit counter disagrees with complete effect history"
          )

        matching_store_sample?(store, instances, prefix.states) ->
          verdict(
            store[:commit_count] == recorded_count,
            ids(commits) ++ refs,
            origin <> ": matching version and commit counter"
          )

        true ->
          unknown(
            "Effect history and retained counter agree, but a matching independent version is unavailable"
          )
      end
    end
  end

  defp check("L5", prefix, _capture, _instances, complete) do
    successes =
      Enum.filter(
        prefix.events,
        &(&1.kind in ["reply_observed", "attempt_reconciled"] and
            get_in(&1, [:post_state, :phase]) == :done)
      )

    checked = Enum.filter(successes, &is_map(get_in(&1, [:fields, :grant])))
    invalid = Enum.reject(checked, &matching_success?/1)
    # A forwarded response is evidence only when its actual Store result is linked.
    linked = Enum.filter(checked, &linked_success?(&1, prefix.events))

    history_verdict(
      linked,
      invalid,
      complete and length(linked) == length(successes),
      "Matching worker grant and result; linked Store reply or positive lookup"
    )
  end

  defp check("L6", prefix, _capture, _instances, complete) do
    rejected =
      Enum.filter(
        events(prefix, "write_rejected"),
        &(get_in(&1, [:fields, :outcome]) == :payload_conflict)
      )

    checked = Enum.filter(rejected, &is_map(get_in(&1, [:fields, :before, :authority])))

    invalid =
      Enum.reject(checked, fn e ->
        before = e.fields.before
        scope = e.fields.request.scope

        e.post_state.records[scope] == before.authority and
          e.post_state.commit_count == before.commit_count and
          e.post_state.record_version == before.record_version
      end)

    history_verdict(
      checked,
      invalid,
      complete and length(checked) == length(rejected),
      "Store rejection preserves exact record, version and counter"
    )
  end

  defp check("L7", prefix, _capture, _instances, complete) do
    reopened = events(prefix, "store_reopened")
    checked = Enum.filter(reopened, &is_map(get_in(&1, [:fields, :before])))

    invalid =
      Enum.reject(checked, fn e ->
        f = e.fields

        f[:before] == f[:after] and f[:after] == f[:file] and
          f[:previous_incarnation] != f[:incarnation_id]
      end)

    history_verdict(
      checked,
      invalid,
      complete and length(checked) == length(reopened),
      "Quiescent replacement compares actual Store snapshot and independent file read; no OS crash claim"
    )
  end

  defp matching_store_sample?(store, instances, states) when is_map(store) do
    sampled = instances["lab.store"]
    retained = states["lab.store"]

    is_map(sampled) and sampled[:incarnation_id] == retained[:incarnation_id] and
      store[:record_version] == get_in(retained, [:state, :record_version])
  end

  defp matching_store_sample?(_, _, _), do: false

  defp missing_commit_evidence?(keys, initial_count, recorded_count) do
    Enum.any?(keys, &is_nil/1) or not is_integer(initial_count) or not is_integer(recorded_count)
  end

  @doc "Check exact authority independently of the enforcement function."
  def exact_commit?(%{
        fields: %{request: r, before: %{authority: a} = before},
        post_state: after_state
      }) do
    effect = get_in(after_state, [:records, r.scope, :effect])

    r.run_id == after_state.run_id and unused_authority_matches?(a, r) and
      effect_matches?(effect, r) and after_state.commit_count == before.commit_count + 1 and
      after_state.record_version == before.record_version + 1
  rescue
    _ -> false
  end

  def exact_commit?(_), do: false

  defp unused_authority_matches?(authority, request) do
    is_map(authority) and authority.scope == request.scope and is_nil(authority.effect) and
      effect_matches?(authority, request)
  end

  defp effect_matches?(effect, request) do
    is_map(effect) and effect.operation_key == request.operation_key and
      effect.payload == request.payload and effect.epoch == request.epoch and
      effect.attempt_id == request.attempt_id and
      effect.owner_incarnation == request.owner_incarnation
  end

  defp matching_success?(%{fields: %{grant: g, result: result}}) when is_map(result),
    do:
      result[:operation_key] == g.operation_key and result[:payload] == g.payload and
        result[:result] == "applied:" <> g.payload

  defp matching_success?(_), do: false

  defp linked_success?(%{kind: "attempt_reconciled"} = e, records) do
    Enum.any?(records, fn lookup ->
      lookup.event_id in e.causal_parents and lookup.kind == "effect_lookup" and
        lookup.fields[:scope] == e.fields.grant.scope and
        lookup.fields[:effect] == e.fields.result
    end)
  end

  defp linked_success?(e, records) do
    Enum.any?(records, fn reply ->
      reply.event_id in e.causal_parents and reply.kind == "reply_forwarded" and
        reply.fields[:message_id] == e.fields[:message_id] and
        Enum.any?(records, fn store ->
          store.event_id in reply.causal_parents and
            store.kind in ["effect_committed", "duplicate_reused"] and
            store.fields[:outcome] == e.fields[:result] and
            store.fields[:message_id] == e.fields[:message_id]
        end)
    end)
  end

  defp events(prefix, kind), do: Enum.filter(prefix.events, &(&1.kind == kind))
  defp ids(events), do: Enum.map(events, & &1.event_id)
  defp unknown(reason), do: {"unknown", [], reason}
  defp verdict(true, refs, explanation), do: {"passed", refs, explanation}
  defp verdict(false, refs, explanation), do: {"violated", refs, explanation}

  defp history_verdict(_, [_ | _] = invalid, _, explanation),
    do: verdict(false, ids(invalid), explanation)

  defp history_verdict([], [], _, _),
    do: {"not_evaluated", [], "No applicable boundary in selected prefix"}

  defp history_verdict(events, [], true, explanation), do: verdict(true, ids(events), explanation)

  defp history_verdict(_, [], false, _),
    do: unknown("Missing or incomplete matching boundary evidence")
end
