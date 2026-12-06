defmodule Benchmark.Ambiguous do
  alias Registry, as: R
  def lookup(registry, key), do: R.lookup(registry, key)
end
