defmodule Benchmark.Queue do
  use GenServer
  def handle_call(:count, _from, state), do: {:reply, length(state), state}
end
