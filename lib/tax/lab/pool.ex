defmodule Tax.Lab.Pool do
  @moduledoc "Actual permit ownership, monitored independently of worker timeout or belief."
  use GenServer
  alias Tax.Atlas.Capture
  alias Tax.Runtime.Observe
  alias Tax.Lab.Worker
  def start_link(run), do: GenServer.start_link(__MODULE__, run, name: __MODULE__)
  def snapshot(pool \\ __MODULE__), do: GenServer.call(pool, :snapshot, 250)

  def acquire(pool, run, attempt, pid),
    do: GenServer.call(pool, {:acquire, run, attempt, pid}, 500)

  def release(run, attempt, pid), do: release(__MODULE__, run, attempt, pid)

  def release(pool, run, attempt, pid),
    do: GenServer.call(pool, {:release, run, attempt, pid}, 500)

  def resize(pool, run, value), do: GenServer.call(pool, {:resize, run, value}, 500)
  @impl true
  def init(run), do: {:ok, %{run: run, capacity: 2, held: %{}}}

  defp view(s),
    do: %{
      run_id: s.run,
      capacity: s.capacity,
      held_count: map_size(s.held),
      attempts: Enum.map(s.held, fn {id, v} -> %{attempt_id: id, owner_incarnation: v.owner} end)
    }

  defp release_edge(caller, pid) when caller == pid do
    case Enum.find(["a", "b"], &(Process.whereis(Worker.name(&1)) == caller)) do
      nil -> nil
      worker -> "lab.worker-#{worker}:calls:lab.pool"
    end
  end

  defp release_edge(_, _), do: nil

  defp report(s, kind, fields, opts \\ []),
    do: Capture.emit(s.run, "lab.pool", kind, fields, view(s), opts)

  @impl true
  def handle_call(:snapshot, _, s), do: {:reply, view(s), s}

  def handle_call({:acquire, run, id, pid}, _, %{run: run} = s) do
    cond do
      not Process.alive?(pid) ->
        {:reply, {:error, :worker_down}, s}

      Map.has_key?(s.held, id) or Enum.any?(s.held, fn {_, v} -> v.pid == pid end) ->
        {:reply, {:error, :already_held}, s}

      map_size(s.held) >= s.capacity ->
        {:reply, {:error, :capacity}, s}

      true ->
        next = %{
          s
          | held:
              Map.put(s.held, id, %{
                pid: pid,
                ref: Process.monitor(pid),
                owner: Observe.incarnation(pid)
              })
        }

        report(
          next,
          "permit_acquired",
          %{attempt_id: id, owner_incarnation: Observe.incarnation(pid)},
          edge: "lab.controller:calls:lab.pool"
        )

        {:reply, :ok, next}
    end
  end

  def handle_call({:acquire, _, _, _}, _, s), do: {:reply, {:error, :stale_context}, s}

  def handle_call({:release, run, id, pid}, {caller, _}, %{run: run} = s) do
    case s.held[id] do
      %{pid: ^pid, ref: ref} ->
        Process.demonitor(ref, [:flush])
        next = %{s | held: Map.delete(s.held, id)}

        report(
          next,
          "permit_released",
          %{
            attempt_id: id,
            owner_incarnation: Observe.incarnation(pid),
            reason: "explicit_release"
          },
          edge: release_edge(caller, pid)
        )

        {:reply, :ok, next}

      _ ->
        {:reply, {:error, :not_owner}, s}
    end
  end

  def handle_call({:release, _, _, _}, _, s), do: {:reply, {:error, :stale_context}, s}

  def handle_call({:resize, run, value}, _, %{run: run} = s)
      when is_integer(value) and value in 1..4 do
    if value < map_size(s.held) do
      report(s, "resize_rejected", %{value: value})
      {:reply, {:error, :held_exceeds_capacity}, s}
    else
      next = %{s | capacity: value}
      report(next, "capacity_changed", %{value: value})
      {:reply, :ok, next}
    end
  end

  def handle_call({:resize, _, _}, _, s), do: {:reply, {:error, :invalid}, s}
  @impl true
  def handle_info({:DOWN, ref, :process, pid, _}, s) do
    case Enum.find(s.held, fn {_, v} -> v.ref == ref and v.pid == pid end) do
      {id, owner} ->
        next = %{s | held: Map.delete(s.held, id)}

        report(next, "permit_released", %{
          attempt_id: id,
          owner_incarnation: owner.owner,
          reason: "owner_down"
        })

        {:noreply, next}

      nil ->
        {:noreply, s}
    end
  end

  def handle_info(_, s), do: {:noreply, s}
end
