defmodule Tax.Core.TwoPhase do
  @moduledoc "Abstract prepared participant and coordinator decision; no real durable log."
  def initial, do: %{phase: "active", decision: "none", participant: "active"}
  # tax:source two_phase
  def step(%{participant: "active"} = s, %{"op" => "prepare"}),
    do:
      {:ok, %{s | participant: "prepared", phase: "prepared"},
       %{node: "prepared", label: "Participant prepared in model"}}

  def step(%{participant: "prepared", decision: "none"} = s, %{"op" => "decide", "value" => v})
      when v in ["commit", "abort"],
      do:
        {:ok, %{s | decision: v, phase: "decision"},
         %{node: "decision", label: "Coordinator decision recorded"}}

  def step(%{participant: "prepared"} = s, %{"op" => "timeout"}),
    do:
      {:ok, %{s | phase: "uncertain"},
       %{node: "uncertain", label: "Prepared participant cannot infer decision"}}

  def step(%{participant: "prepared", decision: v} = s, %{"op" => "deliver"})
      when v in ["commit", "abort"],
      do:
        {:ok, %{s | participant: v, phase: "resolved"},
         %{node: "resolved", label: "Decision delivered: #{v}"}}

  def step(_, _), do: {:error, :invalid_action}

  def laws(s),
    do: %{"2PC-1" => s.participant not in ["commit", "abort"] or s.participant == s.decision}
end
