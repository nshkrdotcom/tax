defmodule Tax.Core.Fence do
  @moduledoc "Single in-memory atomic sink model. No durability, distributed lock, or real lease."
  def initial, do: %{epoch: 1, effects: %{}, commit_count: 0}

  # tax:source fence
  def step(s, %{"op" => "advance"}),
    do: {:ok, %{s | epoch: s.epoch + 1}, %{node: "authority", label: "Epoch advanced"}}

  def step(s, %{"op" => "commit", "epoch" => e, "key" => k, "payload" => p}) do
    cond do
      e != s.epoch ->
        {:ok, s, %{node: "stale", label: "Authority rejected"}}

      Map.has_key?(s.effects, k) and s.effects[k] != p ->
        {:ok, s, %{node: "conflict", label: "Conflicting payload rejected"}}

      Map.has_key?(s.effects, k) ->
        {:ok, s, %{node: "duplicate", label: "Existing effect reused"}}

      true ->
        {:ok, %{s | effects: Map.put(s.effects, k, p), commit_count: s.commit_count + 1},
         %{node: "committed", label: "Atomic effect committed in model"}}
    end
  end

  def step(_, _), do: {:error, :invalid_action}
  def laws(s), do: %{"FEN-1" => s.commit_count == map_size(s.effects)}
end
