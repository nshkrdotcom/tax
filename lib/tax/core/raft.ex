defmodule Tax.Core.Raft do
  @moduledoc "Election-only abstract model: 3 fixed voters, no logs, persistence, messages or timing."
  @members ["A", "B", "C"]
  def initial, do: %{term: 0, votes: %{}, leaders: %{}, candidates: []}

  # tax:source raft
  def step(s, %{"op" => "term"}),
    do:
      {:ok, %{s | term: s.term + 1, votes: %{}, candidates: []},
       %{node: "follower", label: "Higher term starts; old authority ends"}}

  def step(s, %{"op" => "candidate", "id" => id}) when id in @members do
    if s.term > 0 and not Map.has_key?(s.leaders, Integer.to_string(s.term)) do
      votes = Map.put_new(s.votes, id, id)

      {:ok, %{s | candidates: Enum.uniq([id | s.candidates]), votes: votes},
       %{node: "candidate", label: "#{id} campaigns in current term"}}
    else
      {:error, :invalid_action}
    end
  end

  def step(s, %{"op" => "vote", "from" => from, "to" => to})
      when from in @members and to in @members do
    if to not in s.candidates do
      {:error, :invalid_action}
    else
      votes = Map.put_new(s.votes, from, to)
      count = Enum.count(votes, fn {_, v} -> v == to end)
      term = Integer.to_string(s.term)

      cond do
        count >= 2 ->
          leaders = Map.update(s.leaders, term, [to], &Enum.uniq([to | &1]))

          {:ok, %{s | votes: votes, leaders: leaders},
           %{node: "leader", label: "#{to} has majority in term #{term}"}}

        Map.has_key?(s.votes, from) and s.votes[from] != to ->
          {:ok, s, %{node: "split", label: "#{from} already voted for #{s.votes[from]}"}}

        true ->
          {:ok, %{s | votes: votes}, %{node: "candidate", label: "Vote recorded; no majority"}}
      end
    end
  end

  def step(_, _), do: {:error, :invalid_action}
  def laws(s), do: %{"RAFT-1" => Enum.all?(s.leaders, fn {_, ids} -> length(ids) <= 1 end)}
end
