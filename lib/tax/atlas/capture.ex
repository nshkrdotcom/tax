defmodule Tax.Atlas.Capture do
  @moduledoc "Bounded per-run owner reports; an accepted prefix, not a consistent cut."
  use GenServer
  alias Tax.Atlas.{Descriptor, Sampler}
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.Observe
  @limit 512
  @byte_limit 4 * 1024 * 1024
  @page_limit 64
  @page_bytes 128 * 1024
  @sample_limit 32
  @sample_bytes 512 * 1024
  @roles ~w(lab.controller lab.pool lab.store lab.channel lab.worker-a lab.worker-b)

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def reset(run, baseline), do: GenServer.call(__MODULE__, {:reset, run, baseline})
  def recover(run, baseline), do: GenServer.call(__MODULE__, {:recover, run, baseline})
  def read, do: GenServer.call(__MODULE__, :read, 250)
  def head, do: GenServer.call(__MODULE__, :head, 250)

  def record_samples(run, epoch, pos, instances),
    do: GenServer.call(__MODULE__, {:record_samples, run, epoch, pos, instances}, 250)

  def emit(run, role, kind, fields, post_state, opts \\ []) when role in @roles do
    key = {__MODULE__, :producer_sequence, role}

    seq =
      case Process.get(key) do
        {^run, n} -> n + 1
        _ -> 1
      end

    Process.put(key, {run, seq})
    incarnation = Observe.incarnation(self())

    ref = %{
      logical_id: role,
      physical_id: role,
      physical_instance_id: role,
      incarnation_id: incarnation
    }

    event = %{
      schema_version: "1.0.0",
      run_id: run,
      role: role,
      kind: kind,
      fields: fields,
      post_state: post_state,
      incarnation_id: incarnation,
      producer_ref: ref,
      subject_ref: ref,
      observer_ref: ref,
      local_seq: seq,
      source_anchor_ids: Descriptor.event_sources(role, kind),
      context: %{
        project_id: "tax",
        vm_id: Observe.vm_id(),
        run_id: run,
        descriptor_revision: Descriptor.revision(),
        catalog_revision: Catalog.revision()
      },
      edge_id: Keyword.get(opts, :edge),
      causal_parents: Keyword.get(opts, :parents, []),
      observed_at_ms: System.system_time(:millisecond)
    }

    try do
      GenServer.call(
        __MODULE__,
        {:append, Map.merge(event, correlation(fields, post_state))},
        250
      )
    catch
      :exit, _ ->
        # The call may have reached the collector despite its missing reply.
        # A later diagnostic from this same producer can establish a missing
        # acknowledgement, not a failed domain operation.
        GenServer.cast(__MODULE__, {:producer_uncertain, run, role, incarnation, seq})
        nil
    end
  end

  # A correlation is a recorded message/attempt identity, not inferred order.
  # Producers use the same message ID for request and its matching reply.
  defp correlation(fields, post) when is_map(fields) do
    request = map_or_empty(fields[:request])
    grant = map_or_empty(fields[:grant] || map_or_empty(post)[:grant])
    scope = first_present(:scope, fields, request, grant)
    message = fields[:message_id]

    %{
      command_id: fields[:command_id],
      job_id: fields[:job_id] || scope,
      operation_key: first_present(:operation_key, fields, request, grant),
      authority_scope: scope,
      epoch: first_present(:epoch, fields, request, grant),
      attempt_id: first_present(:attempt_id, fields, request, grant),
      message_id: message,
      correlation_id: message
    }
    |> Map.reject(fn {_, value} -> is_nil(value) end)
  end

  defp correlation(_, _), do: %{}

  defp first_present(key, fields, request, grant), do: fields[key] || request[key] || grant[key]

  defp map_or_empty(value) when is_map(value), do: value
  defp map_or_empty(_), do: %{}

  @impl true
  def init(_), do: {:ok, empty(nil, %{})}

  defp empty(run, baseline, discontinuity \\ nil),
    do: %{
      run_id: run,
      epoch: Observe.run_id(),
      baseline: baseline,
      records: [],
      head: 0,
      bytes: byte_size(Jason.encode!(baseline)),
      independent_samples: [],
      independent_sample_bytes: 0,
      omitted_samples: 0,
      dropped: 0,
      rejected: 0,
      foreign_rejected: 0,
      gap_count: 0,
      missing_parent_count: 0,
      first_loss_after_pos: nil,
      losses: [],
      omitted_losses: 0,
      discontinuity: discontinuity,
      sequences: %{},
      status: "recording"
    }

  @impl true
  def handle_call({:reset, run, baseline}, _, s) do
    if valid_baseline?(run, baseline),
      do: {:reply, :ok, empty(run, baseline)},
      else: {:reply, {:error, :invalid_baseline}, s}
  end

  def handle_call({:recover, run, baseline}, _, %{run_id: nil} = s) do
    if valid_baseline?(run, baseline),
      do: {:reply, :ok, empty(run, baseline, "Collector restarted; prior prefix unavailable")},
      else: {:reply, {:error, :invalid_baseline}, s}
  end

  def handle_call({:recover, _, _}, _, s), do: {:reply, :ok, s}

  def handle_call(:read, _, s),
    do: {:reply, public_capture(s), s}

  def handle_call(:head, _, s),
    do: {:reply, Map.take(s, [:run_id, :epoch, :head, :status]), s}

  def handle_call({:record_samples, run, epoch, pos, instances}, {pid, _}, s) do
    if pid == Process.whereis(Tax.Atlas.Sampler) and s.run_id == run and s.epoch == epoch and
         s.head == pos and s.status == "recording" and is_map(instances) do
      {:reply, :ok, retain_samples(s, instances)}
    else
      {:reply, {:error, :sample_scope_changed}, s}
    end
  end

  def handle_call({:append, %{run_id: run} = event}, {pid, _}, %{run_id: run} = s)
      when not is_nil(run) do
    if valid_event?(event) and event.incarnation_id == Observe.incarnation(pid) do
      key = {event.role, event.incarnation_id}
      previous = Map.get(s.sequences, key, 0)

      if event.local_seq <= previous do
        {:reply, nil, note_loss(%{s | rejected: s.rejected + 1}, event, "duplicate_sequence")}
      else
        append(s, event, key, previous)
      end
    else
      {:reply, nil, note_loss(%{s | rejected: s.rejected + 1}, event, "invalid_report")}
    end
  end

  def handle_call({:append, _}, _, s),
    do: {:reply, nil, %{s | foreign_rejected: s.foreign_rejected + 1}}

  @impl true
  def handle_cast({:producer_uncertain, run, role, inc, seq}, %{run_id: run} = s)
      when is_binary(run) and role in @roles and is_binary(inc) and is_integer(seq) and seq > 0 do
    if Map.get(s.sequences, {role, inc}, 0) >= seq do
      {:noreply, s}
    else
      event = %{role: role, incarnation_id: inc, local_seq: seq}
      {:noreply, note_loss(s, event, "producer_ack_unknown")}
    end
  end

  def handle_cast(_, s), do: {:noreply, s}

  defp public_capture(s),
    do: s |> Map.put(:records, Enum.reverse(s.records)) |> Map.delete(:sequences)

  # Samples never append an event or advance the capture head. Retain only
  # independent observations that match the exact retained state/incarnation
  # at an unchanged head. They are point observations, not a consistent cut.
  defp retain_samples(s, instances) do
    case frame_at(public_capture(s), s.run_id, s.epoch, s.head) do
      {:ok, prefix} ->
        matching = Map.filter(instances, &matching_sample?(&1, prefix.states, s.run_id))

        if map_size(matching) > 0 and
             not Enum.any?(s.independent_samples, &(&1.position == s.head)) do
          entry = %{position: s.head, instances: matching}
          bytes = byte_size(Jason.encode!(entry)) + 32

          trim_samples(%{
            s
            | independent_samples: [Map.put(entry, :bytes, bytes) | s.independent_samples],
              independent_sample_bytes: s.independent_sample_bytes + bytes
          })
        else
          s
        end

      _ ->
        s
    end
  end

  defp matching_sample?({role, sample}, states, run) do
    case {states[role], sample} do
      {%{state: state, incarnation_id: inc},
       %{state: state, incarnation_id: inc, quality: %{status: "fresh"}}}
      when is_map(state) and is_binary(inc) ->
        state[:run_id] == run

      _ ->
        false
    end
  end

  defp trim_samples(s) do
    if length(s.independent_samples) > @sample_limit or
         s.independent_sample_bytes > @sample_bytes or
         s.bytes + s.independent_sample_bytes > @byte_limit do
      case List.pop_at(s.independent_samples, -1) do
        {nil, _} ->
          s

        {entry, remaining} ->
          trim_samples(%{
            s
            | independent_samples: remaining,
              independent_sample_bytes: s.independent_sample_bytes - entry.bytes,
              omitted_samples: s.omitted_samples + 1
          })
      end
    else
      s
    end
  end

  defp valid_baseline?(run, baseline) when is_binary(run) and is_map(baseline) do
    byte_size(run) in 1..64 and map_size(baseline) <= length(@roles) and
      Enum.all?(baseline, &valid_baseline_entry?/1) and
      case Jason.encode(baseline) do
        {:ok, bytes} -> byte_size(bytes) <= @byte_limit
        _ -> false
      end
  end

  defp valid_baseline?(_, _), do: false

  defp valid_baseline_entry?({role, %{state: state, incarnation_id: inc}}) do
    role in @roles and (is_map(state) or is_nil(state)) and (is_binary(inc) or is_nil(inc))
  end

  defp valid_baseline_entry?(_), do: false

  # Bounded diagnostics preserve the first incomplete boundary even when
  # a producer never emits another report. No untrusted field payload retained.
  defp note_loss(s, event, reason) do
    role = if event[:role] in @roles, do: event.role
    seq = event[:local_seq]
    inc = event[:incarnation_id]

    loss = %{
      after_pos: s.head,
      reason: reason,
      role: role,
      incarnation_id:
        if(is_binary(inc) and byte_size(inc) <= 128 and String.valid?(inc), do: inc),
      local_seq: if(is_integer(seq) and seq in 1..9_007_199_254_740_991, do: seq)
    }

    %{
      s
      | first_loss_after_pos: s.first_loss_after_pos || s.head,
        losses: Enum.take([loss | s.losses], 32),
        omitted_losses: s.omitted_losses + if(length(s.losses) >= 32, do: 1, else: 0)
    }
  end

  defp valid_event?(
         %{
           schema_version: "1.0.0",
           run_id: run,
           role: role,
           kind: kind,
           context: context,
           incarnation_id: inc,
           local_seq: seq,
           producer_ref: ref,
           subject_ref: ref,
           observer_ref: ref,
           source_anchor_ids: refs,
           fields: fields,
           post_state: post,
           causal_parents: parents,
           edge_id: edge,
           observed_at_ms: time
         } = event
       ) do
    valid_producer?(role, run, inc, seq, time) and
      ref == %{
        logical_id: role,
        physical_id: role,
        physical_instance_id: role,
        incarnation_id: inc
      } and
      valid_context?(context, run) and valid_sources?(role, kind, refs) and
      valid_payload?(fields, post, parents) and valid_edge?(edge, kind, role) and
      post_run_matches?(post, run) and event_correlation_matches?(event, fields, post)
  end

  defp valid_event?(_), do: false

  defp post_run_matches?(%{run_id: run}, expected), do: run == expected
  defp post_run_matches?(_, _), do: true

  defp event_correlation_matches?(event, fields, post) do
    reported =
      Map.take(event, [
        :command_id,
        :job_id,
        :operation_key,
        :authority_scope,
        :epoch,
        :attempt_id,
        :message_id,
        :correlation_id
      ])

    expected = correlation(fields, post)
    valid_correlation?(expected) and reported == expected
  end

  defp valid_producer?(role, run, inc, seq, time) do
    role in @roles and is_binary(run) and byte_size(run) <= 64 and
      is_binary(inc) and byte_size(inc) <= 128 and is_integer(seq) and seq > 0 and
      seq <= 9_007_199_254_740_991 and is_integer(time)
  end

  defp valid_context?(context, run) when is_map(context) do
    context[:project_id] == "tax" and context[:run_id] == run and
      context[:vm_id] == Observe.vm_id() and
      context[:descriptor_revision] == Descriptor.revision() and
      context[:catalog_revision] == Catalog.revision()
  end

  defp valid_context?(_, _), do: false

  defp valid_sources?(role, kind, refs) do
    sources = Descriptor.event_sources(role, kind)
    sources != [] and sources == refs
  end

  defp valid_payload?(fields, post, parents) do
    is_map(fields) and (is_map(post) or is_nil(post)) and is_list(parents) and
      length(parents) <= 8 and Enum.all?(parents, &(is_binary(&1) and byte_size(&1) <= 128)) and
      match?({:ok, _}, Jason.encode(fields)) and match?({:ok, _}, Jason.encode(post))
  end

  defp valid_correlation?(fields) do
    Enum.all?(fields, fn
      {:epoch, value} -> is_integer(value) and value in 0..9_007_199_254_740_991
      {_, value} -> is_binary(value) and byte_size(value) in 1..128 and String.valid?(value)
    end)
  end

  defp valid_edge?(nil, _, _), do: true

  defp valid_edge?(edge, kind, role) do
    Enum.any?(Descriptor.document()["edges"], fn e ->
      e["id"] == edge and kind in e["observable_events"] and
        Enum.any?([e["from"], e["to"]], fn endpoint ->
          Descriptor.node(endpoint["node"])["physical_id"] == role
        end)
    end)
  end

  defp append(s, event, key, previous) do
    pos = s.head + 1

    {known, missing} =
      Enum.split_with(event.causal_parents, fn id ->
        Enum.any?(s.records, &(&1.event_id == id))
      end)

    gap = if event.local_seq > previous + 1, do: %{from: previous + 1, to: event.local_seq - 1}

    event =
      Map.merge(event, %{
        capture_pos: pos,
        seq: pos,
        event_id: s.epoch <> ":" <> Integer.to_string(pos),
        journal_epoch: s.epoch,
        context: Map.put(event.context, :journal_epoch, s.epoch),
        accepted_at_ms: System.system_time(:millisecond),
        causal_parents: known,
        missing_parents: missing,
        producer_gap: gap,
        declared_boundary: declared_boundary(event.edge_id),
        provenance: "observed"
      })

    bytes = byte_size(Jason.encode!(event)) + 1

    if s.status != "recording" or s.head >= @limit or s.bytes + bytes > @byte_limit or
         bytes > @page_bytes - 2 do
      next = %{s | status: "capped", dropped: s.dropped + 1}
      {:reply, nil, note_loss(next, event, "capture_limit")}
    else
      next = %{
        s
        | records: [event | s.records],
          head: pos,
          bytes: s.bytes + bytes,
          sequences: Map.put(s.sequences, key, event.local_seq),
          gap_count: s.gap_count + if(gap, do: 1, else: 0),
          missing_parent_count: s.missing_parent_count + length(missing)
      }

      {:reply, event.event_id, trim_samples(next)}
    end
  end

  defp declared_boundary(nil), do: nil

  defp declared_boundary(id) do
    case Enum.find(Descriptor.document()["edges"], &(&1["id"] == id)) do
      nil ->
        nil

      edge ->
        Map.new([{"from", edge["from"]}, {"to", edge["to"]}], fn {side, endpoint} ->
          {side,
           %{
             logical_id: endpoint["node"],
             port: endpoint["port"],
             physical_id: Descriptor.node(endpoint["node"])["physical_id"]
           }}
        end)
    end
  end

  @doc "Bounded page ending at the selected position, with explicit transport omissions."
  def page(%{records: records, head: head}, position, ending)
      when is_integer(position) and position >= 0 and position <= head and
             is_integer(ending) and ending >= 0 and ending <= position do
    {rows, bytes} =
      records
      |> Enum.take(ending)
      |> Enum.reverse()
      |> Enum.take(@page_limit)
      |> Enum.reduce_while({[], 2}, fn event, {acc, size} ->
        next = size + byte_size(Jason.encode!(event)) + 1
        if next <= @page_bytes, do: {:cont, {[event | acc], next}}, else: {:halt, {acc, size}}
      end)

    first =
      case rows do
        [event | _] -> event.capture_pos
        [] -> ending + 1
      end

    %{
      events: rows,
      first: first,
      ending: ending,
      position: position,
      bytes: bytes,
      older: max(first - 1, 0),
      newer: next_page_end(records, position, ending),
      omitted_count: position - length(rows)
    }
  end

  def page(_, _, _), do: nil

  defp next_page_end(records, position, ending) do
    records
    |> Enum.take(position)
    |> Enum.drop(ending)
    |> Enum.take(@page_limit)
    |> Enum.reduce_while({ending, 2}, fn event, {pos, bytes} ->
      next = bytes + byte_size(Jason.encode!(event)) + 1
      if next <= @page_bytes, do: {:cont, {pos + 1, next}}, else: {:halt, {pos, bytes}}
    end)
    |> elem(0)
  end

  @doc "Fold only an explicitly matched retained prefix. Later records never enter the result."
  def frame_at(
        %{run_id: run, epoch: epoch, records: records, baseline: baseline, head: head} = capture,
        run,
        epoch,
        pos
      )
      when is_binary(run) and is_binary(epoch) and is_integer(pos) and is_integer(head) and
             is_list(records) and is_map(baseline) and pos >= 0 and pos <= head do
    prefix = Enum.take(records, pos)

    if accepted_prefix?(prefix, run, epoch, pos) do
      {states, _retired} =
        Enum.reduce(prefix, {baseline, MapSet.new()}, fn event, acc ->
          event |> fold(acc) |> lifecycle(event)
        end)

      {:ok,
       %{
         states: states,
         lifecycle: lifecycle_history(baseline, prefix),
         incarnation_positions: incarnation_positions(baseline, prefix, capture),
         events: prefix,
         pos: pos,
         head: head,
         run_id: run,
         independent_samples: samples_at(capture, pos)
       }}
    else
      {:error, :history_unavailable}
    end
  end

  def frame_at(_, _, _, _), do: {:error, :history_unavailable}

  # Remember the last position at which each incarnation was the folded owner.
  # A replacement event must not become the previous owner's state.
  defp incarnation_positions(baseline, events, capture) do
    initial = owner_positions(baseline, 0, %{})

    {_, positions} =
      Enum.reduce(events, {{baseline, MapSet.new()}, initial}, fn event, {acc, positions} ->
        next = event |> fold(acc) |> lifecycle(event)
        {states, _} = next
        {next, owner_positions(states, event.capture_pos, positions)}
      end)

    pos = length(events)

    capture
    |> Map.get(:independent_samples, [])
    |> Enum.filter(&(&1.position <= pos))
    |> Enum.sort_by(& &1.position)
    |> Enum.reduce(positions, &sample_positions/2)
    |> Map.values()
    |> Enum.sort_by(& &1.position, :desc)
    |> Enum.take(128)
  end

  defp owner_positions(states, position, positions) do
    Enum.reduce(states, positions, fn {role, sample}, acc ->
      if is_binary(sample.incarnation_id) do
        key = {role, sample.incarnation_id}
        prior = Map.get(acc, key, %{})

        row = %{
          role: role,
          incarnation_id: sample.incarnation_id,
          position: position,
          evidence_position:
            if(is_map(sample.state), do: position, else: prior[:evidence_position])
        }

        Map.put(acc, key, row)
      else
        acc
      end
    end)
  end

  defp sample_positions(entry, positions) do
    Enum.reduce(entry.instances, positions, fn {role, sample}, acc ->
      key = {role, sample.incarnation_id}

      if Map.has_key?(acc, key),
        do: Map.update!(acc, key, &Map.put(&1, :sample_position, entry.position)),
        else: acc
    end)
  end

  # A retained lifecycle is a report, not a new process probe. The selected
  # prefix is the only input, including when an old incarnation is selected.
  defp lifecycle_history(baseline, events) do
    initial =
      Enum.map(baseline, fn {role, sample} ->
        %{
          role: role,
          incarnation_id: sample.incarnation_id,
          position: 0,
          status: "reset baseline",
          event_id: nil
        }
      end)

    {_, rows} =
      Enum.reduce(events, {{baseline, MapSet.new()}, initial}, fn e, {acc, rows} ->
        {before, _} = acc
        next = e |> fold(acc) |> lifecycle(e)
        {after_states, _} = next

        changes =
          Enum.flat_map(after_states, fn {role, sample} ->
            lifecycle_changes(role, before[role], sample, e)
          end)

        {next, Enum.take(rows ++ changes, -128)}
      end)

    rows
  end

  defp lifecycle_changes(role, old, sample, event) do
    if is_nil(old) or old.incarnation_id != sample.incarnation_id or
         Map.get(old, :runtime_status) != Map.get(sample, :runtime_status) do
      detail = %{role: role, position: event.capture_pos, event_id: event.event_id}

      current =
        Map.merge(detail, %{
          incarnation_id: sample.incarnation_id,
          status: Map.get(sample, :runtime_status, "owner report")
        })

      if old && old.incarnation_id != sample.incarnation_id do
        prior =
          Map.merge(detail, %{
            incarnation_id: old.incarnation_id,
            status: "superseded in retained reports"
          })

        [prior, current]
      else
        [current]
      end
    else
      []
    end
  end

  @doc "Independent metric points retained at or before the selected prefix."
  def metric_history(capture, pos) do
    capture
    |> Map.get(:independent_samples, [])
    |> Enum.filter(&(&1.position <= pos))
    |> Enum.sort_by(& &1.position)
    |> Enum.reduce(%{}, &add_metric_entry/2)
    |> Enum.map(fn {{role, inc, metric}, samples} ->
      %{
        physical_instance_id: role,
        incarnation_id: inc,
        metric_id: metric,
        unit: Sampler.metric_unit(metric),
        kind: if(metric == :reductions, do: "counter", else: "gauge"),
        samples: samples |> Enum.reverse() |> Enum.sort_by(& &1.timestamp_ms)
      }
    end)
    |> Enum.sort_by(&{&1.physical_instance_id, &1.incarnation_id, &1.metric_id})
  end

  defp add_metric_entry(entry, series) do
    Enum.reduce(entry.instances, series, fn {role, sample}, rows ->
      add_metric_points(rows, entry.position, role, sample)
    end)
  end

  defp add_metric_points(rows, position, role, sample) do
    point = %{
      timestamp_ms: sample.sample_at_ms,
      quality: "retained_independent_sample",
      sample_id: "sample:#{role}:#{sample.incarnation_id}:#{sample.sample_at_ms}",
      position: position
    }

    Enum.reduce(Map.get(sample, :metrics, %{}), rows, fn {metric, value}, series ->
      key = {role, sample.incarnation_id, metric}
      observation = Map.put(point, :value, value)
      Map.update(series, key, [observation], &[observation | &1])
    end)
  end

  defp samples_at(capture, pos) do
    case Enum.find(Map.get(capture, :independent_samples, []), &(&1.position == pos)) do
      %{instances: instances} -> instances
      _ -> %{}
    end
  end

  defp accepted_prefix?(records, run, epoch, pos) do
    length(records) == pos and
      Enum.all?(Enum.with_index(records, 1), fn
        {%{
           run_id: ^run,
           journal_epoch: ^epoch,
           capture_pos: index,
           event_id: id,
           context: context
         }, index} ->
          id == epoch <> ":" <> Integer.to_string(index) and
            valid_context?(context, run) and context[:journal_epoch] == epoch

        _ ->
          false
      end)
  end

  @doc "Quality scoped to the selected prefix; trailing loss is explicit at the current head."
  def prefix_quality(capture, events, pos) do
    first_loss = Map.get(capture, :first_loss_after_pos)
    loss_visible = is_integer(first_loss) and (first_loss < pos or pos == capture.head)

    %{
      gap_count: Enum.count(events, &(not is_nil(Map.get(&1, :producer_gap)))),
      missing_parent_count: Enum.sum(Enum.map(events, &length(&1.missing_parents))),
      collector_loss: loss_visible,
      first_loss_after_pos: if(loss_visible, do: first_loss),
      discontinuity: capture.discontinuity,
      losses:
        Enum.filter(Map.get(capture, :losses, []), fn loss ->
          loss.after_pos < pos or (pos == capture.head and loss.after_pos == pos)
        end)
    }
  end

  defp lifecycle(
         {states, retired},
         %{role: "lab.controller", kind: kind, fields: %{target: target, incarnation_id: inc}} = e
       )
       when kind in ["worker_down", "worker_suspended", "worker_resumed"] do
    if get_in(states, [target, :incarnation_id]) == inc do
      sample = %{
        state: nil,
        incarnation_id: inc,
        event_id: e.event_id,
        runtime_status: lifecycle_status(kind)
      }

      retired = if kind == "worker_down", do: MapSet.put(retired, {target, inc}), else: retired
      {Map.put(states, target, sample), retired}
    else
      {states, retired}
    end
  end

  defp lifecycle(
         {states, retired},
         %{
           role: "lab.controller",
           kind: "store_reopened",
           fields: %{incarnation_id: inc, previous_incarnation: previous, after: state}
         } = e
       ) do
    sample = %{
      state: Map.merge(state, %{profile: "synced-file", write_gate: "open"}),
      incarnation_id: inc,
      event_id: e.event_id,
      runtime_status: "unknown"
    }

    {Map.put(states, "lab.store", sample), MapSet.put(retired, {"lab.store", previous})}
  end

  defp lifecycle(
         {states, retired},
         %{
           role: "lab.controller",
           kind: "store_replacement_blocked",
           fields: %{incarnation_id: inc, previous_incarnation: previous}
         } = e
       ) do
    sample = %{
      state: nil,
      incarnation_id: inc,
      event_id: e.event_id,
      runtime_status: "replacement blocked; state unavailable"
    }

    {Map.put(states, "lab.store", sample), MapSet.put(retired, {"lab.store", previous})}
  end

  defp lifecycle(
         {states, retired},
         %{
           role: "lab.pool",
           kind: "permit_released",
           fields: %{reason: "owner_down", owner_incarnation: inc}
         } = e
       ) do
    Enum.reduce(["lab.worker-a", "lab.worker-b"], {states, retired}, fn role, {acc, gone} ->
      if get_in(acc, [role, :incarnation_id]) == inc do
        {Map.put(acc, role, %{
           state: nil,
           incarnation_id: inc,
           event_id: e.event_id,
           runtime_status: "down"
         }), MapSet.put(gone, {role, inc})}
      else
        {acc, gone}
      end
    end)
  end

  defp lifecycle(acc, _), do: acc
  defp lifecycle_status("worker_down"), do: "down"
  defp lifecycle_status("worker_suspended"), do: "suspended"
  defp lifecycle_status(_), do: "unknown"

  defp fold(e, {states, retired}) do
    key = {e.role, e.incarnation_id}
    previous = states[e.role]

    if is_map(e.post_state) and not MapSet.member?(retired, key) do
      retired =
        if previous && previous.incarnation_id != e.incarnation_id,
          do: MapSet.put(retired, {e.role, previous.incarnation_id}),
          else: retired

      sample = %{
        state: e.post_state,
        incarnation_id: e.incarnation_id,
        event_id: e.event_id,
        observed_at_ms: e.observed_at_ms,
        producer_gap: Map.get(e, :producer_gap)
      }

      {Map.put(states, e.role, sample), retired}
    else
      {states, retired}
    end
  end
end
