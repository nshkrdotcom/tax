defmodule Benchmark.Conditional do
  alias Phoenix.PubSub, as: Bus
  def subscribe(bus, topic), do: Bus.subscribe(bus, topic)
  def publish(bus, topic, msg), do: Bus.broadcast(bus, topic, msg)
end
