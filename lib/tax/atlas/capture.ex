defmodule Tax.Atlas.Capture do
  @moduledoc "Bounded per-run owner reports; an accepted prefix, not a consistent cut."
  use GenServer
  alias Tax.Runtime.Observe
  @limit 512
  @byte_limit 4 * 1024 * 1024

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def reset(run, baseline), do: GenServer.call(__MODULE__, {:reset, run, baseline})
  def read, do: GenServer.call(__MODULE__, :read, 250)

  def emit(run, role, kind, fields, post_state, opts \\ []) do
    event = %{
      run_id: run,
      role: role,
      kind: kind,
      fields: fields,
      post_state: post_state,
      incarnation_id: Observe.incarnation(self()),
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

  defp empty(run, baseline),
    do: %{
      run_id: run,
      epoch: Observe.run_id(),
      baseline: baseline,
      records: [],
      head: 0,
      bytes: byte_size(Jason.encode!(baseline)),
      dropped: 0,
      status: "recording"
    }

  @impl true
  def handle_call({:reset, run, baseline}, _, _), do: {:reply, :ok, empty(run, baseline)}
  def handle_call(:read, _, s), do: {:reply, %{s | records: Enum.reverse(s.records)}, s}

  def handle_call({:append, %{run_id: run} = event}, _, %{run_id: run} = s)
      when not is_nil(run) do
    pos = s.head + 1

    {known, missing} =
      Enum.split_with(event.causal_parents, fn id ->
        Enum.any?(s.records, &(&1.event_id == id))
      end)

    event =
      Map.merge(event, %{
        capture_pos: pos,
        event_id: s.epoch <> ":" <> Integer.to_string(pos),
        journal_epoch: s.epoch,
        accepted_at_ms: System.system_time(:millisecond),
        causal_parents: known,
        missing_parents: missing,
        provenance: "observed"
      })

    bytes = byte_size(Jason.encode!(event)) + 1

    if s.status != "recording" or s.head >= @limit or s.bytes + bytes > @byte_limit do
      {:reply, nil, %{s | status: "capped", dropped: s.dropped + 1}}
    else
      {:reply, event.event_id,
       %{s | records: [event | s.records], head: pos, bytes: s.bytes + bytes}}
    end
  end

  def handle_call({:append, _}, _, s), do: {:reply, nil, s}

  @doc "Fold only an explicitly matched retained prefix. Later records never enter the result."
  def frame_at(
        %{run_id: run, epoch: epoch, records: records, baseline: baseline, head: head},
        run,
        epoch,
        pos
      )
      when is_integer(pos) and pos >= 0 and pos <= head do
    prefix = Enum.take(records, pos)

    states =
      Enum.reduce(prefix, baseline, fn e, acc ->
        if is_map(e.post_state),
          do:
            Map.put(acc, e.role, %{
              state: e.post_state,
              incarnation_id: e.incarnation_id,
              event_id: e.event_id
            }),
          else: acc
      end)

    {:ok, %{states: states, events: prefix, pos: pos, head: head}}
  end

  def frame_at(_, _, _, _), do: {:error, :history_unavailable}
end
