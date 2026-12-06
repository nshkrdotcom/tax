defmodule Tax.Core.Inputs do
  @moduledoc "Finite admission experiment inputs. Reject, never coerce, browser values."
  @members ~w(A B C D)
  @ops ~w(acquire release)
  @ids ~w(admission genserver)
  @limit 16

  def editable?(id), do: id in @ids

  def validate(id, %{"capacity" => capacity, "actions" => actions})
      when id in @ids and is_integer(capacity) and capacity in 1..4 and
             is_list(actions) and length(actions) in 1..@limit do
    if Enum.all?(actions, &valid_action?/1) do
      {:ok, %{capacity: capacity, actions: actions}}
    else
      {:error, "Use acquire/release and keys A through D only"}
    end
  end

  def validate(_, _), do: {:error, "Capacity 1–4 and 1–16 allowed actions required"}

  defp valid_action?(%{"op" => op, "key" => key} = action),
    do: map_size(action) == 2 and op in @ops and key in @members

  defp valid_action?(_), do: false
end
