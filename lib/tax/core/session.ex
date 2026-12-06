defmodule Tax.Core.Session do
  @moduledoc "Pure selection and cursor reducer. Run ownership and timers belong to LiveView."
  alias Tax.Core.{Inputs, Model}

  def new(card), do: select(card, hd(card["scenarios"]))

  def select(card, scenario) do
    %{
      card: card,
      scenario: scenario["id"],
      frames: Model.frames(card, scenario),
      cursor: 0,
      inputs: nil
    }
  end

  def configure(session, params) do
    with {:ok, inputs} <- Inputs.validate(session.card["id"], params) do
      scenario = %{"actions" => inputs.actions}

      {:ok,
       %{
         session
         | inputs: inputs,
           frames: Model.frames(session.card, scenario, inputs.capacity),
           cursor: 0
       }}
    end
  end

  def actions(%{inputs: %{actions: actions}}), do: actions

  def actions(session) do
    Enum.find(session.card["scenarios"], &(&1["id"] == session.scenario))["actions"]
  end

  # tax:source session
  def step(session, delta) when delta in [-1, 1],
    do: %{session | cursor: max(0, min(length(session.frames) - 1, session.cursor + delta))}

  def seek(session, index) when is_integer(index),
    do: %{session | cursor: max(0, min(length(session.frames) - 1, index))}

  def current(session), do: Enum.at(session.frames, session.cursor)
end
