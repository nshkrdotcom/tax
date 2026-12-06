defmodule Tax.Core.Model do
  @moduledoc "Explicit trusted model registry; never resolve user strings into atoms or modules."
  alias Tax.Core.{Admission, Delivery, Fence, Paxos, Raft, TwoPhase}

  @models %{
    "admission" => Admission,
    "genserver" => Admission,
    "delivery" => Delivery,
    "fence" => Fence,
    "raft" => Raft,
    "two-phase" => TwoPhase,
    "paxos" => Paxos
  }

  def module(id), do: Map.get(@models, id)

  def initial(id) do
    case module(id) do
      nil -> %{}
      m -> m.initial()
    end
  end

  # tax:source model
  def frames(card, scenario, capacity \\ nil) do
    id = card["id"]

    state =
      if id in ["admission", "genserver"] and not is_nil(capacity),
        do: Admission.initial(capacity),
        else: initial(id)

    initial = %{
      node: card["initial"],
      label: "Initial state",
      state: state,
      laws: laws(id, state),
      provenance: provenance(id)
    }

    frames =
      case module(id) do
        nil ->
          [initial | Enum.map(scenario["actions"], &walkthrough/1)]

        m ->
          {_, frames} =
            Enum.reduce(scenario["actions"], {initial.state, [initial]}, fn action,
                                                                            {state, acc} ->
              append_frame(m.step(state, action), state, acc, id)
            end)

          Enum.reverse(frames)
      end

    frames
    |> Enum.with_index()
    |> Enum.map(fn {frame, i} ->
      parents =
        if i > 0 and frame.provenance == "modeled" and not is_nil(frame.node),
          do: ["model:" <> Integer.to_string(i - 1)],
          else: []

      Map.merge(frame, %{frame_id: "model:" <> Integer.to_string(i), causal_parents: parents})
    end)
  end

  defp append_frame({:ok, next, fact}, _state, frames, id) do
    frame = Map.merge(fact, %{state: next, laws: laws(id, next), provenance: "modeled"})
    {next, [frame | frames]}
  end

  defp append_frame({:error, reason}, state, frames, _id) do
    frame = %{
      node: nil,
      outcome: "rejected",
      label: "Invalid action: #{reason}",
      state: state,
      laws: %{},
      provenance: "modeled"
    }

    {state, [frame | frames]}
  end

  defp walkthrough(action),
    do: %{
      node: action["node"],
      label: action["label"],
      state: %{},
      laws: %{},
      provenance: "illustrative"
    }

  defp laws(id, state), do: if(m = module(id), do: m.laws(state), else: %{})
  defp provenance(id), do: if(module(id), do: "modeled", else: "illustrative")
end
