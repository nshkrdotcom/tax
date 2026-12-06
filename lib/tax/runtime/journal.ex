defmodule Tax.Runtime.Journal do
  @moduledoc "Bounded in-memory observation history. Not a durable log or total causal order."
  use GenServer
  @limit 256

  def start_link(opts), do: GenServer.start_link(__MODULE__, nil, opts)
  def append(event), do: GenServer.call(__MODULE__, {:append, event}, 1_000)

  def read(mechanism, run_id \\ nil),
    do: GenServer.call(__MODULE__, {:read, mechanism, run_id}, 1_000)

  def atlas_snapshot, do: GenServer.call(__MODULE__, :atlas_snapshot, 250)

  @impl true
  def init(_),
    do:
      {:ok,
       %{
         epoch: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false),
         seq: 0,
         queue: :queue.new(),
         retained: 0
       }}

  @impl true
  # tax:source journal
  def handle_call({:append, event}, _from, s) do
    seq = s.seq + 1

    # A parent is a supplied reference, never inferred from arrival order.
    # Keep unresolved references separately instead of silently joining epochs.
    parents = Map.get(event, :causal_parents, [])
    retained = :queue.to_list(s.queue)

    {known, missing} =
      Enum.split_with(parents, fn parent ->
        Enum.any?(
          retained,
          &(&1.event_id == parent and &1.run_id == event.run_id and
              &1.mechanism == event.mechanism)
        )
      end)

    stamped =
      Map.merge(event, %{
        causal_parents: known,
        missing_parents: missing,
        seq: seq,
        event_id: s.epoch <> ":" <> Integer.to_string(seq),
        journal_epoch: s.epoch,
        observed_at_ms: System.system_time(:millisecond),
        provenance: "observed"
      })

    q = :queue.in(stamped, s.queue)
    q = if s.retained >= @limit, do: elem(:queue.out(q), 1), else: q
    {:reply, stamped, %{s | seq: seq, queue: q, retained: min(s.retained + 1, @limit)}}
  end

  def handle_call({:read, mechanism, run_id}, _from, s) do
    events =
      s.queue
      |> :queue.to_list()
      |> Enum.filter(&(&1.mechanism == mechanism and (is_nil(run_id) or &1.run_id == run_id)))

    {:reply,
     %{
       epoch: s.epoch,
       head: s.seq,
       retained: s.retained,
       evicted: max(0, s.seq - s.retained),
       events: events
     }, s}
  end

  def handle_call(:atlas_snapshot, _from, s) do
    {:reply,
     %{
       epoch: s.epoch,
       head: s.seq,
       retained: s.retained,
       evicted: max(0, s.seq - s.retained),
       events: :queue.to_list(s.queue) |> Enum.take(-32)
     }, s}
  end
end
