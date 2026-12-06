defmodule Tax.Core.Comparison do
  @moduledoc "Exact scoped comparison against independent state probes, not command replies."

  def compare(expected, observed) when is_map(expected) and is_map(observed) do
    keys = Map.keys(expected)
    missing = Enum.reject(keys, &Map.has_key?(observed, &1))
    differences = Enum.filter(keys -- missing, &(expected[&1] !== observed[&1]))

    status =
      cond do
        differences != [] -> "mismatch"
        missing != [] -> "unknown"
        true -> "match"
      end

    %{
      status: status,
      expected: expected,
      observed: observed,
      missing: missing,
      differences: differences,
      provenance: "derived",
      scope: "Expected fields at one barrier, not universal conformance"
    }
  end

  def compare(expected, _),
    do: %{
      status: "unknown",
      expected: expected,
      observed: nil,
      provenance: "derived",
      scope: "Independent probe unavailable"
    }
end
