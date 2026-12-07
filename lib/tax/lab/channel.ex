defmodule Tax.Lab.Channel do
  @moduledoc "Bounded asynchronous envelopes; explicit suppression is distinct from timeout."
  use GenServer
  alias Tax.Atlas.Capture
  def start_link(run), do: GenServer.start_link(__MODULE__, run, name: __MODULE__)
  def snapshot(channel \\ __MODULE__), do: GenServer.call(channel, :snapshot, 250)

  def rule(channel, run, kind, worker),
    do: GenServer.call(channel, {:rule, run, kind, worker}, 500)

  def release(channel, run, id), do: GenServer.call(channel, {:release, run, id}, 500)

  def open(channel, run), do: GenServer.call(channel, {:open, run}, 500)
  def prepare_restart(store), do: GenServer.call(__MODULE__, {:prepare_restart, store}, 500)
  def attach_store(store), do: GenServer.call(__MODULE__, {:attach_store, store}, 500)
  def submit(envelope, parent), do: GenServer.cast(__MODULE__, {:submit, envelope, parent})
  @impl true
  def init(run) do
    store = Process.whereis(Tax.Lab.Store)

    {:ok,
     %{
       run: run,
       store: store,
       monitor: Process.monitor(store),
       pending: %{},
       held: %{},
       rules: %{},
       blocked: true
     }}
  end

  defp view(s),
    do: %{
      run_id: s.run,
      pending_count: map_size(s.pending),
      pending: Enum.map(s.pending, fn {_, v} -> public(v) end),
      held: Enum.map(s.held, fn {_, v} -> public(v) end),
      rules: s.rules,
      blocked: s.blocked
    }

  defp public(e), do: %{message_id: e.id, worker_id: e.worker, request: e.request}

  defp report(s, kind, e, parent, edge \\ nil, extra \\ %{}),
    do:
      Capture.emit(s.run, "lab.channel", kind, Map.merge(public(e), extra), view(s),
        parents: Enum.filter([parent], &is_binary/1),
        edge: edge
      )

  @impl true
  def handle_call(:snapshot, _, s), do: {:reply, view(s), s}

  # Only the initial run readiness handshake opens a newly started Channel.
  # Unexpected supervisor replacements must not accept old envelopes.
  def handle_call({:open, run}, _, %{run: run, blocked: true, store: store} = s)
      when is_pid(store) do
    if store == Process.whereis(Tax.Lab.Store) and Process.alive?(store),
      do: {:reply, :ok, %{s | blocked: false}},
      else: {:reply, {:error, :store_unavailable}, s}
  end

  def handle_call({:open, _}, _, s), do: {:reply, {:error, :invalid_run}, s}

  def handle_call({:prepare_restart, store}, _, %{store: store, blocked: false} = s) do
    if map_size(s.pending) == 0 and map_size(s.held) == 0 do
      Process.demonitor(s.monitor, [:flush])
      {:reply, :ok, %{s | blocked: true, store: nil, monitor: nil}}
    else
      {:reply, {:error, :channel_not_quiescent}, s}
    end
  end

  def handle_call({:attach_store, store}, _, %{blocked: true, store: nil} = s) do
    if is_pid(store) and store == Process.whereis(Tax.Lab.Store) and Process.alive?(store) do
      {:reply, :ok, %{s | blocked: false, store: store, monitor: Process.monitor(store)}}
    else
      {:reply, {:error, :store_unavailable}, s}
    end
  end

  def handle_call({:prepare_restart, _}, _, s), do: {:reply, {:error, :invalid_restart}, s}
  def handle_call({:attach_store, _}, _, s), do: {:reply, {:error, :invalid_restart}, s}

  def handle_call({:rule, run, kind, worker}, {caller, _}, %{run: run, blocked: false} = s)
      when kind in [:hold, :drop] and worker in ["a", "b"] do
    next = %{s | rules: Map.put(s.rules, kind, worker)}

    Capture.emit(
      s.run,
      "lab.channel",
      "rule_installed",
      %{rule: kind, worker_id: worker},
      view(next),
      edge: controller_edge(caller)
    )

    {:reply, :ok, next}
  end

  def handle_call({:rule, _, _, _}, _, s), do: {:reply, {:error, :invalid_rule}, s}

  def handle_call({:release, run, id}, {caller, _}, %{run: run, blocked: false} = s) do
    case Map.pop(s.held, id) do
      {nil, _} ->
        Capture.emit(
          s.run,
          "lab.channel",
          "release_rejected",
          %{message_id: id, reason: :not_held},
          view(s),
          edge: controller_edge(caller)
        )

        {:reply, {:error, :not_held}, s}

      {e, held} ->
        next = %{s | held: held}
        event = report(next, "message_released", e, e[:held_event], request_edge(e))

        report(next, "release_command_applied", e, event, controller_edge(caller))
        {:reply, :ok, forward(next, e, event)}
    end
  end

  def handle_call({:release, _, _}, _, s), do: {:reply, {:error, :channel_unavailable}, s}

  @impl true
  def handle_cast({:submit, e, parent}, s) do
    cond do
      e.request.run_id != s.run ->
        report(s, "ingress_rejected", e, parent)
        {:noreply, s}

      Map.has_key?(s.pending, e.id) or Map.has_key?(s.held, e.id) ->
        report(s, "ingress_rejected", e, parent, request_edge(e), %{reason: :duplicate_message})
        {:noreply, s}

      s.blocked or at_capacity?(s, e.worker) ->
        reason = if s.blocked, do: :channel_blocked, else: :channel_capacity
        notify_unknown(s, e, parent, reason)
        {:noreply, s}

      true ->
        {:noreply, receive_envelope(s, e, parent)}
    end
  end

  defp at_capacity?(s, worker) do
    map_size(s.pending) + map_size(s.held) >= 32 or
      (s.rules[:hold] == worker and map_size(s.held) >= 8)
  end

  defp request_edge(%{worker: worker}) when worker in ["a", "b"],
    do: "lab.worker-#{worker}:messages:lab.channel"

  defp request_edge(_), do: nil

  defp receive_envelope(s, envelope, parent) do
    edge = request_edge(envelope)
    event = report(s, "channel_received", envelope, parent, edge)

    if s.rules[:hold] == envelope.worker do
      next = %{
        s
        | held: Map.put(s.held, envelope.id, envelope),
          rules: Map.delete(s.rules, :hold)
      }

      held_event = report(next, "message_held", envelope, event, edge)
      put_in(next.held[envelope.id][:held_event], held_event)
    else
      forward(s, envelope, event)
    end
  end

  defp forward(s, e, parent) do
    next = %{s | pending: Map.put(s.pending, e.id, e)}
    event = report(next, "request_forwarded", e, parent, "lab.channel:writes:lab.sink")
    send(s.store, {:write, self(), e, event})
    next
  end

  @impl true
  def handle_info({:store_result, store, id, kind, result, parent}, %{store: store} = s) do
    case Map.pop(s.pending, id) do
      {nil, _} ->
        {:noreply, s}

      {e, pending} ->
        next = %{s | pending: pending}

        received =
          report(next, "store_result_received", e, parent, "lab.sink:messages:lab.channel", %{
            result_kind: kind,
            outcome: result
          })

        {:noreply, deliver_result(next, e, kind, result, received || parent)}
    end
  end

  def handle_info({:store_unknown, store, id, parent}, %{store: store} = s) do
    case Map.pop(s.pending, id) do
      {nil, _} ->
        {:noreply, s}

      {e, pending} ->
        next = %{s | pending: pending}

        received =
          report(next, "store_unknown_received", e, parent, "lab.sink:messages:lab.channel")

        notify_unknown(next, e, received || parent, :store_unknown)
        {:noreply, next}
    end
  end

  def handle_info({:DOWN, ref, :process, store, _}, %{monitor: ref, store: store} = s) do
    next = %{s | blocked: true, pending: %{}, held: %{}}
    event = Capture.emit(s.run, "lab.channel", "store_unavailable", %{}, view(next))

    for {_, e} <- Map.merge(s.pending, s.held), do: notify_unknown(next, e, event, :store_down)
    {:noreply, next}
  end

  def handle_info(_, s), do: {:noreply, s}

  defp controller_edge(caller) do
    if caller == Process.whereis(Tax.Lab.Controller), do: "lab.controller:calls:lab.channel"
  end

  defp reply_edge(%{worker: worker}) when worker in ["a", "b"],
    do: "lab.channel:messages:lab.worker-#{worker}"

  defp reply_edge(_), do: nil

  defp notify_unknown(s, envelope, parent, reason) do
    event =
      report(s, "outcome_unknown", envelope, parent, reply_edge(envelope), %{reason: reason})

    send(envelope.pid, {:lab_unknown, envelope.id, event})
  end

  defp deliver_result(s, envelope, kind, result, parent) do
    if s.rules[:drop] == envelope.worker do
      next = %{s | rules: Map.delete(s.rules, :drop)}

      report(next, "message_dropped", envelope, parent, reply_edge(envelope), %{
        result_kind: kind,
        outcome: result
      })

      next
    else
      event =
        report(s, "reply_forwarded", envelope, parent, reply_edge(envelope), %{
          result_kind: kind,
          outcome: result
        })

      send(envelope.pid, {:lab_reply, self(), envelope.id, kind, result, event})
      s
    end
  end
end
