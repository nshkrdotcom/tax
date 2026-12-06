defmodule Tax.Core.Explorer do
  @moduledoc "Small deterministic breadth-first explorer over a declared finite command alphabet. Not a general model checker."
  alias Tax.Core.Model
  @max_depth 6
  @max_states 2_000

  # tax:source explorer
  @spec check(map(), non_neg_integer(), pos_integer()) :: map()
  def check(card, depth \\ 4, limit \\ 512) do
    depth = min(max(depth, 0), @max_depth)
    limit = min(max(limit, 1), @max_states)

    case Model.module(card["id"]) do
      nil ->
        %{status: "not_applicable", reason: "No executable model"}

      model ->
        alphabet =
          card["scenarios"]
          |> Enum.flat_map(& &1["actions"])
          |> Enum.map(&Map.drop(&1, ["preview_node", "preview_label"]))
          |> Enum.uniq()

        state = model.initial()
        q = :queue.in({state, []}, :queue.new())

        ctx = %{
          model: model,
          alphabet: alphabet,
          depth: depth,
          limit: limit,
          visited: MapSet.new([state]),
          transitions: 0
        }

        search(q, ctx)
    end
  end

  defp search(queue, ctx) do
    case :queue.out(queue) do
      {:empty, _} ->
        summary(ctx, "bounded_pass")

      {{:value, {state, path}}, rest} ->
        failures =
          ctx.model.laws(state)
          |> Enum.reject(fn {_, holds} -> holds end)
          |> Enum.map(&elem(&1, 0))

        cond do
          failures != [] ->
            Map.merge(summary(ctx, "counterexample"), %{
              failed_laws: failures,
              path: Enum.reverse(path),
              state: state
            })

          length(path) >= ctx.depth ->
            search(rest, ctx)

          true ->
            case expand(state, path, rest, ctx) do
              {:ok, next, updated} -> search(next, updated)
              {:limit, updated} -> summary(updated, "inconclusive")
            end
        end
    end
  end

  defp expand(state, path, queue, ctx) do
    Enum.reduce_while(ctx.alphabet, {:ok, queue, ctx}, fn action, {:ok, q, c} ->
      case c.model.step(state, action) do
        {:error, _} ->
          {:cont, {:ok, q, c}}

        {:ok, next, _fact} ->
          c = %{c | transitions: c.transitions + 1}

          cond do
            MapSet.member?(c.visited, next) ->
              {:cont, {:ok, q, c}}

            MapSet.size(c.visited) >= c.limit ->
              {:halt, {:limit, c}}

            true ->
              {:cont,
               {:ok, :queue.in({next, [action | path]}, q),
                %{c | visited: MapSet.put(c.visited, next)}}}
          end
      end
    end)
  end

  defp summary(c, status) do
    %{
      status: status,
      discovered_states: MapSet.size(c.visited),
      transitions: c.transitions,
      depth: c.depth,
      state_limit: c.limit,
      alphabet_size: length(c.alphabet),
      scope:
        "Curated action alphabet; shortest-state-path BFS; model only. Not an implementation proof."
    }
  end
end
