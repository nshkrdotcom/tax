defmodule Benchmark.Worker do
  alias Task.Supervisor, as: WorkerPool
  def run(pool) do
    task = WorkerPool.async_nolink(pool, fn -> 42 end)
    Task.yield(task, 100)
  end
end
