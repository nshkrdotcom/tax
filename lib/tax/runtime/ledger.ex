defmodule Tax.Runtime.Ledger do
  @moduledoc "GenServer shell around Admission; the shared instance can exercise itself locally."
  use GenServer
  alias Tax.Core.Admission
  alias Tax.Runtime.Observe

  def start_link(opts) do
    GenServer.start_link(
      __MODULE__,
      {Admission.initial(Keyword.get(opts, :capacity, 2)), Keyword.get(opts, :demo, false)},
      Keyword.take(opts, [:name])
    )
  end

  def command(pid, action), do: GenServer.call(pid, {:command, action}, 1_000)

  def pulse(pid, key) when is_binary(key) and byte_size(key) in 1..64,
    do: GenServer.call(pid, {:pulse, key}, 1_000)

  def pulse(_, _), do: {:error, :invalid_action}
  def snapshot(pid), do: GenServer.call(pid, :snapshot, 1_000)

  @impl true
  def init({model, demo}) do
    if demo, do: Process.send_after(self(), :demo_tick, 2_500)
    {:ok, %{model: model, demo: demo}}
  end

  @impl true
  # tax:source ledger
  def handle_call({:command, action}, _from, state) do
    case Admission.step(state.model, action) do
      {:ok, next, fact} -> {:reply, {:ok, next, fact}, %{state | model: next}}
      error -> {:reply, error, state}
    end
  end

  # A single owner callback owns both transitions. Even if the caller dies,
  # the acquired permit cannot survive this operation or release another key.
  def handle_call({:pulse, key}, _from, state) do
    {:ok, acquired, fact} = Admission.step(state.model, %{"op" => "acquire", "key" => key})

    {next, samples} =
      if fact.node == "held" do
        {:ok, released, release} = Admission.step(acquired, %{"op" => "release", "key" => key})
        {released, [{fact, acquired}, {release, released}]}
      else
        {acquired, [{fact, acquired}]}
      end

    {:reply, {self(), samples}, %{state | model: next}}
  end

  def handle_call(:snapshot, _from, state), do: {:reply, state.model, state}

  @impl true
  def handle_info(:demo_tick, %{demo: true} = state) do
    op = if "heartbeat" in state.model.held, do: "release", else: "acquire"
    {:ok, next, fact} = Admission.step(state.model, %{"op" => op, "key" => "heartbeat"})
    {:noreply, %{state | model: next}, {:continue, {:report_tick, fact}}}
  end

  def handle_info(_, state), do: {:noreply, state}

  @impl true
  # tax:source heartbeat
  def handle_continue({:report_tick, fact}, state) do
    # The next local process state is installed before this continuation. No durable effect is claimed.
    run = "shared-ledger"

    for id <- ["genserver", "admission"] do
      Observe.emit(id, run, fact.node, "Shared ledger heartbeat: " <> fact.label, state.model,
        owner: self()
      )
    end

    Process.send_after(self(), :demo_tick, 2_500)
    {:noreply, state}
  end
end
