defmodule Tax.Atlas.Capture do
  @moduledoc "Bounded per-run owner reports; an accepted prefix, not a consistent cut."
  use GenServer
  alias Tax.Atlas.Descriptor
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.Observe
  @limit 512
  @byte_limit 4 * 1024 * 1024
  @page_limit 64
  @page_bytes 128 * 1024
  @roles ~w(lab.controller lab.pool lab.store lab.channel lab.worker-a lab.worker-b)

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def reset(run, baseline), do: GenServer.call(__MODULE__, {:reset, run, baseline})
  def recover(run, baseline), do: GenServer.call(__MODULE__, {:recover, run, baseline})
  def read, do: GenServer.call(__MODULE__, :read, 250)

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

    GenServer.call(__MODULE__, {:append, event}, 250)
  catch
    :exit, _ -> nil
  end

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
      dropped: 0,
      rejected: 0,
      foreign_rejected: 0,
      gap_count: 0,
      missing_parent_count: 0,
      discontinuity: discontinuity,
      sequences: %{},
      status: "recording"
    }

  @impl true
  def handle_call({:reset, run, baseline}, _, _), do: {:reply, :ok, empty(run, baseline)}

  def handle_call({:recover, run, baseline}, _, %{run_id: nil} = _s),
    do: {:reply, :ok, empty(run, baseline, "Collector restarted; prior prefix unavailable")}

  def handle_call({:recover, _, _}, _, s), do: {:reply, :ok, s}

  def handle_call(:read, _, s),
    do: {:reply, s |> Map.put(:records, Enum.reverse(s.records)) |> Map.delete(:sequences), s}

  def handle_call({:append, %{run_id: run} = event}, _, %{run_id: run} = s)
      when not is_nil(run) do
    if valid_event?(event) do
      key = {event.role, event.incarnation_id}
      previous = Map.get(s.sequences, key, 0)

      if event.local_seq <= previous do
        {:reply, nil, %{s | rejected: s.rejected + 1}}
      else
        append(s, event, key, previous)
      end
    else
      {:reply, nil, %{s | rejected: s.rejected + 1}}
    end
  end

  def handle_call({:append, _}, _, s),
    do: {:reply, nil, %{s | foreign_rejected: s.foreign_rejected + 1}}

  defp valid_event?(%{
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
       }) do
    valid_producer?(role, run, inc, seq, time) and
      ref == %{
        logical_id: role,
        physical_id: role,
        physical_instance_id: role,
        incarnation_id: inc
      } and
      valid_context?(context, run) and valid_sources?(role, kind, refs) and
      valid_payload?(fields, post, parents) and valid_edge?(edge, kind)
  end

  defp valid_event?(_), do: false

  defp valid_producer?(role, run, inc, seq, time) do
    role in @roles and is_binary(run) and byte_size(run) <= 64 and
      is_binary(inc) and byte_size(inc) <= 128 and is_integer(seq) and seq > 0 and
      seq <= 9_007_199_254_740_991 and is_integer(time)
  end

  defp valid_context?(context, run) when is_map(context) do
    context[:run_id] == run and context[:vm_id] == Observe.vm_id() and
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

  defp valid_edge?(nil, _), do: true

  defp valid_edge?(edge, kind) do
    Enum.any?(
      Descriptor.document()["edges"],
      &(&1["id"] == edge and kind in &1["observable_events"])
    )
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
        provenance: "observed"
      })

    bytes = byte_size(Jason.encode!(event)) + 1

    if s.status != "recording" or s.head >= @limit or s.bytes + bytes > @byte_limit or
         bytes > @page_bytes - 2 do
      {:reply, nil, %{s | status: "capped", dropped: s.dropped + 1}}
    else
      {:reply, event.event_id,
       %{
         s
         | records: [event | s.records],
           head: pos,
           bytes: s.bytes + bytes,
           sequences: Map.put(s.sequences, key, event.local_seq),
           gap_count: s.gap_count + if(gap, do: 1, else: 0),
           missing_parent_count: s.missing_parent_count + length(missing)
       }}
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
        %{run_id: run, epoch: epoch, records: records, baseline: baseline, head: head},
        run,
        epoch,
        pos
      )
      when is_binary(run) and is_binary(epoch) and is_integer(pos) and pos >= 0 and pos <= head do
    prefix = Enum.take(records, pos)

    {states, _retired} =
      Enum.reduce(prefix, {baseline, MapSet.new()}, fn event, acc ->
        event |> fold(acc) |> lifecycle(event)
      end)

    {:ok, %{states: states, events: prefix, pos: pos, head: head}}
  end

  def frame_at(_, _, _, _), do: {:error, :history_unavailable}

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
