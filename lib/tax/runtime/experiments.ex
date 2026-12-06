defmodule Tax.Runtime.Experiments do
  @moduledoc "Allowlisted finite experiments on real local processes. Never evaluates source or shells."
  alias Tax.Runtime.{Delivery, Ledger, Observe, RunWorker}
  @runnable ~w(admission genserver delivery task supervisor registry pubsub)
  def runnable?(id), do: id in @runnable

  # tax:source run
  def execute(id, run, actions) when id in ["admission", "genserver"] do
    {:ok, pid} = Ledger.start_link([])

    try do
      Observe.emit(id, run, "ready", "Isolated ledger started", Ledger.snapshot(pid))

      Enum.each(actions, fn action ->
        {:ok, state, fact} = Ledger.command(pid, action)
        Observe.emit(id, run, fact.node, fact.label, state)
      end)

      {:ok, "Real GenServer commands completed; volatile state only"}
    after
      GenServer.stop(pid)
    end
  end

  def execute("delivery", run, actions) do
    {:ok, pid} = Delivery.start_link()

    try do
      Observe.emit("delivery", run, "ready", "gen_statem started")

      Enum.each(actions, fn action ->
        {:ok, state, fact} = Delivery.command(pid, action)
        Observe.emit("delivery", run, fact.node, fact.label, state)
      end)

      {:ok, "Actual gen_statem calls completed; commit evidence was fixture input"}
    after
      :gen_statem.stop(pid)
    end
  end

  # tax:source task
  def execute("task", run, _) do
    Observe.emit("task", run, "spawn", "Starting supervised local task")

    case start_nested_task() do
      {:ok, task} ->
        await_task(task, run)

      {:error, message} ->
        Observe.emit("task", run, "down", "Nested task capacity unavailable")
        {:error, message}
    end
  end

  # tax:source supervisor
  def execute("supervisor", run, _) do
    {:ok, sup} =
      Supervisor.start_link([{Ledger, []}],
        strategy: :one_for_one,
        max_restarts: 3,
        max_seconds: 5
      )

    try do
      [{_, old, _, _}] = Supervisor.which_children(sup)
      Observe.emit("supervisor", run, "child", "Fixture child running")
      GenServer.stop(old, :shutdown)
      Observe.emit("supervisor", run, "exit", "Original child stopped")

      case await_child(sup, old, 50) do
        {:ok, new} ->
          Observe.emit("supervisor", run, "restart", "Different live child observed", %{
            changed: new != old
          })

          {:ok, "Restart observed; state is not restored"}

        :timeout ->
          {:error, "Replacement not observed before deadline"}
      end
    after
      Supervisor.stop(sup)
    end
  end

  # tax:source registry
  def execute("registry", run, _) do
    {:ok, _} = Registry.register(Tax.Registry, run, :fixture)

    try do
      Observe.emit("registry", run, "register", "Registered run-scoped local key")
      found = Registry.lookup(Tax.Registry, run) == [{self(), :fixture}]
      Observe.emit("registry", run, "lookup", "Lookup completed", %{owner_matches: found})
      if found, do: {:ok, "Local lookup matched"}, else: {:error, "Lookup did not match"}
    after
      Registry.unregister(Tax.Registry, run)
      Observe.emit("registry", run, "removed", "Key unregistered")
    end
  end

  # tax:source pubsub
  def execute("pubsub", run, _) do
    topic = "tax:fixture:" <> run
    :ok = Phoenix.PubSub.subscribe(Tax.PubSub, topic)

    try do
      Observe.emit("pubsub", run, "subscribe", "Run-scoped topic subscribed")
      :ok = Phoenix.PubSub.broadcast(Tax.PubSub, topic, {:fixture, run})
      Observe.emit("pubsub", run, "broadcast", "Broadcast returned")

      receive do
        {:fixture, ^run} ->
          Observe.emit("pubsub", run, "receive", "Subscriber received fixture")
          {:ok, "Local delivery observed"}
      after
        500 -> {:error, "Message not observed before deadline"}
      end
    after
      Phoenix.PubSub.unsubscribe(Tax.PubSub, topic)
    end
  end

  def execute(_, _, _), do: {:error, "No real adapter for this mechanism"}

  defp start_nested_task do
    {:ok, Task.Supervisor.async(Tax.TaskSupervisor, fn -> Enum.sum(1..100) end)}
  rescue
    error in RuntimeError ->
      if RunWorker.capacity_error?(error),
        do: {:error, "Experiment capacity unavailable for nested task"},
        else: reraise(error, __STACKTRACE__)
  end

  defp await_task(task, run) do
    Observe.emit("task", run, "working", "Task started; caller holds monitor reference")
    result = Task.yield(task, 500) || Task.shutdown(task, :brutal_kill)

    case result do
      {:ok, 5050} ->
        Observe.emit("task", run, "result", "Received task result", %{sum: 5050})
        {:ok, "Task result observed"}

      _ ->
        Observe.emit("task", run, "down", "Task did not return expected result")
        {:error, "Task result unavailable"}
    end
  end

  defp await_child(_, _, 0), do: :timeout

  defp await_child(sup, old, tries) do
    case Supervisor.which_children(sup) do
      [{_, pid, _, _}] when is_pid(pid) and pid != old ->
        {:ok, pid}

      _ ->
        Process.sleep(10)
        await_child(sup, old, tries - 1)
    end
  end

  # tax:source shared
  def pulse(run \\ Observe.run_id()) do
    {owner, samples} = Ledger.pulse(Ledger, "pulse:" <> Observe.run_id())
    Enum.each(["genserver", "admission"], &emit_pulse(&1, run, owner, samples))
    {:ok, "Shared lab pulse completed; no permit retained by pulse"}
  end

  defp emit_pulse(id, run, owner, samples) do
    Enum.reduce(samples, nil, fn {fact, state}, parent ->
      event =
        Observe.emit(id, run, fact.node, "Shared ledger pulse: " <> fact.label, state,
          owner: owner,
          shared: true,
          causal_parents: List.wrap(parent)
        )

      if is_map(event), do: event.event_id, else: nil
    end)
  end
end
