defmodule Tax.Runtime.RunWorker do
  @moduledoc "Supervised run worker with a bounded lifetime tied to the LiveView owner."

  # Pinned Task.Supervisor async raises a RuntimeError for max_children.
  # Do not label unrelated RuntimeErrors as saturation.
  def capacity_error?(%RuntimeError{message: message}),
    do: String.contains?(message, "maximum number of tasks")

  def start(owner, fun) do
    Task.Supervisor.async_nolink(Tax.TaskSupervisor, fn ->
      worker = self()
      spawn(fn -> watch(owner, worker) end)
      fun.()
    end)
  end

  defp watch(owner, worker) do
    owner_ref = Process.monitor(owner)
    worker_ref = Process.monitor(worker)

    receive do
      {:DOWN, ^owner_ref, :process, ^owner, _} -> Process.exit(worker, :kill)
      {:DOWN, ^worker_ref, :process, ^worker, _} -> :ok
    end
  end
end
