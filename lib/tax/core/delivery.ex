defmodule Tax.Core.Delivery do
  @moduledoc "A small evidence lifecycle; unknown is not failure and never authorizes a retry."
  @type state :: %{phase: String.t(), attempts: non_neg_integer(), evidence: String.t()}
  def initial, do: %{phase: "ready", attempts: 0, evidence: "none"}

  # tax:source delivery
  def step(%{phase: "ready"} = s, %{"op" => "dispatch"}),
    do: transition(%{s | attempts: s.attempts + 1}, "running", "Dispatched")

  def step(%{phase: "running"} = s, %{"op" => "timeout"}),
    do: transition(s, "unknown", "Local timeout; effect unknown")

  def step(%{phase: phase} = s, %{"op" => "confirm"}) when phase in ["running", "unknown"],
    do: transition(%{s | evidence: "committed"}, "done", "Fixture supplied commit evidence")

  def step(%{phase: "unknown"} = s, %{"op" => "retry"}),
    do: transition(s, "unknown", "Retry denied without evidence")

  def step(_, _), do: {:error, :invalid_action}

  def laws(s),
    do: %{"DEL-1" => s.phase != "done" or s.evidence == "committed", "DEL-2" => s.attempts <= 1}

  defp transition(s, phase, label), do: {:ok, %{s | phase: phase}, %{node: phase, label: label}}
end
