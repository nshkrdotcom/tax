defmodule Benchmark.Decoy do
  # Names, comments and strings do not establish a mechanism.
  def handle_call(a, b, c), do: {a, b, c}
  def fake, do: "use GenServer; Registry.register(x,y,z)"
  def vote(a), do: a
end
