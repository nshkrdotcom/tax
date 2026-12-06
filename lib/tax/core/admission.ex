defmodule Tax.Core.Admission do
  @moduledoc "Bounded admission: no clock, process, randomness, IO, or implicit state."

  @type state :: %{capacity: pos_integer(), held: [String.t()]}
  @spec initial(pos_integer()) :: state()
  def initial(capacity \\ 2) when is_integer(capacity) and capacity > 0,
    do: %{capacity: capacity, held: []}

  @spec step(state(), map()) :: {:ok, state(), map()} | {:error, :invalid_action}
  # tax:source admission
  def step(state, %{"op" => "acquire", "key" => key}) when is_binary(key) do
    cond do
      key in state.held ->
        {:ok, state, %{node: "duplicate", label: "Permit already held"}}

      length(state.held) >= state.capacity ->
        {:ok, state, %{node: "denied", label: "Capacity reached"}}

      true ->
        {:ok, %{state | held: state.held ++ [key]}, %{node: "held", label: "Permit acquired"}}
    end
  end

  def step(state, %{"op" => "release", "key" => key}) when is_binary(key) do
    {:ok, %{state | held: List.delete(state.held, key)},
     %{node: "released", label: "Release is idempotent"}}
  end

  def step(_state, _action), do: {:error, :invalid_action}

  @spec laws(state()) :: map()
  def laws(state) do
    %{
      "CAP-1" => length(state.held) <= state.capacity,
      "CAP-2" => length(state.held) == length(Enum.uniq(state.held))
    }
  end
end
