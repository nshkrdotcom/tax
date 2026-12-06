defmodule Benchmark.Receiver do
  @behaviour :gen_statem
  def handle_event(_kind, _event, _phase, _data), do: :keep_state_and_data
end
