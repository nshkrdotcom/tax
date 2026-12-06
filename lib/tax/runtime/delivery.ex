defmodule Tax.Runtime.Delivery do
  @moduledoc "A real gen_statem adapter; only the process owns lifecycle state."
  @behaviour :gen_statem
  alias Tax.Core.Delivery

  def start_link, do: :gen_statem.start_link(__MODULE__, [], [])
  def command(pid, action), do: :gen_statem.call(pid, action, 1_000)
  def snapshot(pid), do: :gen_statem.call(pid, :snapshot, 1_000)
  @impl true
  def callback_mode, do: :handle_event_function
  @impl true
  def init(_), do: {:ok, "ready", Delivery.initial()}

  @impl true
  # tax:source statem
  def handle_event({:call, from}, :snapshot, _phase, data),
    do: {:keep_state_and_data, [{:reply, from, data}]}

  def handle_event({:call, from}, action, _phase, data) do
    case Delivery.step(data, action) do
      {:ok, next, fact} -> {:next_state, next.phase, next, [{:reply, from, {:ok, next, fact}}]}
      error -> {:keep_state_and_data, [{:reply, from, error}]}
    end
  end

  def handle_event(_, _, _, _), do: :keep_state_and_data
end
