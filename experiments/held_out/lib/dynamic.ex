defmodule Benchmark.Dynamic do
  def run(mod, pool) do
    task = apply(mod, :async_nolink, [pool, fn -> 7 end])
    apply(Task, :yield, [task, 100])
  end
end
