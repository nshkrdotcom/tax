defmodule Tax.Core.Paxos do
  @moduledoc """
  Single-decree abstract ballot model: fixed 3 acceptors, atomic phase operations.
  Prepare installs the current ballot on its entire quorum. Accept cannot be
  preempted in reachable states: the defensive promise check only rejects
  inconsistent externally supplied states. Interleaved proposers are not modeled.
  """
  @ids ["A", "B", "C"]
  def initial,
    do: %{promises: %{}, accepted: %{}, ballot: 0, quorum: [], proposal: nil, chosen: []}

  # tax:source paxos
  def step(s, %{"op" => "prepare", "ballot" => b, "quorum" => q, "value" => v}) do
    if valid_quorum?(q) and is_integer(b) and b > s.ballot and
         Enum.all?(q, &(b > Map.get(s.promises, &1, 0))) do
      prior =
        q
        |> Enum.map(&Map.get(s.accepted, &1))
        |> Enum.reject(&is_nil/1)
        |> Enum.max_by(& &1.ballot, fn -> nil end)

      proposal = if prior, do: prior.value, else: v
      promises = Enum.reduce(q, s.promises, &Map.put(&2, &1, b))

      {:ok, %{s | promises: promises, ballot: b, quorum: q, proposal: proposal},
       %{node: "adopt", label: "Ballot #{b}: propose #{proposal}"}}
    else
      {:error, :invalid_action}
    end
  end

  def step(%{quorum: q, ballot: b, proposal: v} = s, %{"op" => "accept"})
      when length(q) >= 2 and not is_nil(v) do
    if Enum.all?(q, &(b >= Map.get(s.promises, &1, 0))) do
      accepted = Enum.reduce(q, s.accepted, &Map.put(&2, &1, %{ballot: b, value: v}))

      {:ok, %{s | accepted: accepted, chosen: Enum.uniq([v | s.chosen])},
       %{node: "chosen", label: "Quorum accepted #{v}"}}
    else
      {:error, :invalid_action}
    end
  end

  def step(_, _), do: {:error, :invalid_action}
  def laws(s), do: %{"PAX-1" => length(s.chosen) <= 1}

  defp valid_quorum?(q) when is_list(q),
    do: length(Enum.uniq(q)) >= 2 and Enum.all?(q, &(&1 in @ids))

  defp valid_quorum?(_), do: false
end
