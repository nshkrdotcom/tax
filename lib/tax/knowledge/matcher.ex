defmodule Tax.Knowledge.Matcher do
  @moduledoc "Deterministic ranking of pre-extracted structural features; never an automatic guarantee."
  @patterns [
    {"genserver", ["use:GenServer", "callback:handle_call/3"]},
    {"delivery", ["behaviour:gen_statem", "callback:handle_event/4"]},
    {"supervisor", ["call:Supervisor.start_link/2", "call:Supervisor.which_children/1"]},
    {"task", ["call:Task.Supervisor.async_nolink/2", "call:Task.yield/2"]},
    {"registry", ["call:Registry.register/3", "call:Registry.lookup/2"]},
    {"pubsub", ["call:Phoenix.PubSub.subscribe/2", "call:Phoenix.PubSub.broadcast/3"]}
  ]
  def rank(features) when is_list(features) do
    set = MapSet.new(features)

    @patterns
    |> Enum.map(fn {id, required} ->
      matched = Enum.filter(required, &MapSet.member?(set, &1))

      %{
        id: id,
        score: length(matched) / length(required),
        matched: matched,
        missing: required -- matched,
        status: "candidate"
      }
    end)
    |> Enum.filter(&(&1.score > 0))
    |> Enum.sort_by(&{-&1.score, &1.id})
  end
end
