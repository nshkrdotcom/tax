defmodule Tax.Lab.Store do
  @moduledoc "Single local owner for authority and effect. A restarted owner begins write-blocked."
  use GenServer
  alias Tax.Atlas.Capture
  alias Tax.Lab.{Channel, Storage, StoreLogic, Worker}
  def start_link(config), do: GenServer.start_link(__MODULE__, config, name: __MODULE__)
  def snapshot(store \\ __MODULE__), do: GenServer.call(store, :snapshot, 250)

  def activate(store, run, job, epoch, attempt, owner, payload),
    do: GenServer.call(store, {:activate, run, job, epoch, attempt, owner, payload}, 500)

  def lookup(job), do: GenServer.call(__MODULE__, {:lookup, job}, 250)

  def lookup_evidence(run, job),
    do: GenServer.call(__MODULE__, {:lookup_evidence, run, job}, 500)

  def gate(open), do: GenServer.call(__MODULE__, {:gate, open}, 250)
  @impl true
  def init({run, "volatile", nil}),
    do: {:ok, %{data: StoreLogic.new(run), profile: "volatile", file: nil, open: false}}

  def init({run, "synced-file", path}) do
    case Storage.read(path, run) do
      {:ok, data} -> {:ok, %{data: data, profile: "synced-file", file: path, open: false}}
      {:error, reason} -> {:stop, reason}
    end
  end

  defp view(s),
    do:
      Map.merge(s.data, %{profile: s.profile, write_gate: if(s.open, do: "open", else: "blocked")})

  defp lookup_edge(caller) do
    case Enum.find(["a", "b"], &(Process.whereis(Worker.name(&1)) == caller)) do
      nil -> nil
      worker -> "lab.worker-#{worker}:reads:lab.store"
    end
  end

  defp persist(%{profile: "volatile"}, _), do: :ok
  defp persist(%{file: file}, data), do: Storage.write(file, data)
  @impl true
  def handle_call(:snapshot, _, s), do: {:reply, view(s), s}
  def handle_call({:lookup, job}, _, s), do: {:reply, get_in(s.data, [:records, job, :effect]), s}

  def handle_call({:lookup_evidence, run, job}, {caller, _}, %{data: %{run_id: run}} = s) do
    effect = get_in(s.data, [:records, job, :effect])

    event =
      Capture.emit(
        s.data.run_id,
        "lab.store",
        "effect_lookup",
        %{scope: job, effect: effect},
        view(s),
        edge: lookup_edge(caller)
      )

    {:reply, {effect, event}, s}
  end

  def handle_call({:lookup_evidence, _, _}, _, s), do: {:reply, {:error, :stale_context}, s}

  def handle_call({:gate, open}, _, s) when is_boolean(open), do: {:reply, :ok, %{s | open: open}}

  def handle_call(
        {:activate, run, job, epoch, attempt, owner, payload},
        from,
        %{open: true, data: %{run_id: run}} = s
      ) do
    case StoreLogic.activate(s.data, job, epoch, attempt, owner, payload) do
      {:ok, next, record} ->
        case persist(s, next) do
          :ok -> {:noreply, %{s | data: next}, {:continue, {:activated, from, record}}}
          {:error, reason} -> {:stop, {:storage_unavailable, reason}, %{s | open: false}}
        end

      error ->
        {:reply, error, s}
    end
  end

  def handle_call({:activate, _, _, _, _, _, _}, _, s),
    do: {:reply, {:error, :write_gate_closed}, s}

  @impl true
  def handle_info({:write, channel, envelope, parent}, s) do
    if channel == Process.whereis(Channel) and s.open do
      commit_write(s, channel, envelope, parent)
    else
      if channel == Process.whereis(Channel) do
        event =
          Capture.emit(
            s.data.run_id,
            "lab.store",
            "write_gate_blocked",
            %{message_id: envelope.id, request: envelope.request, reason: :write_gate_closed},
            view(s),
            parents: Enum.filter([parent], &is_binary/1),
            edge: "lab.channel:writes:lab.sink"
          )

        send(channel, {:store_unknown, self(), envelope.id, event})
      end

      {:noreply, s}
    end
  end

  def handle_info(_, s), do: {:noreply, s}

  defp commit_write(s, channel, envelope, parent) do
    request = envelope.request

    before = %{
      authority: s.data.records[request.scope],
      record_version: s.data.record_version,
      commit_count: s.data.commit_count
    }

    received =
      Capture.emit(
        s.data.run_id,
        "lab.store",
        "store_received",
        %{message_id: envelope.id, request: request},
        view(s),
        parents: Enum.filter([parent], &is_binary/1),
        edge: "lab.channel:writes:lab.sink"
      )

    envelope = Map.put(envelope, :before, before)
    parent = received || parent

    case StoreLogic.commit(s.data, request) do
      {:ok, next, kind, effect} ->
        persisted = if next == s.data, do: :ok, else: persist(s, next)

        case persisted do
          :ok ->
            {:noreply, %{s | data: next},
             {:continue, {:result, channel, envelope, parent, kind, effect}}}

          {:error, reason} ->
            {:stop, {:storage_unavailable, reason}, %{s | open: false}}
        end

      {:error, reason} ->
        {:noreply, s, {:continue, {:result, channel, envelope, parent, :write_rejected, reason}}}
    end
  end

  @impl true
  def handle_continue({:activated, from, record}, s) do
    {caller, _} = from

    edge =
      if caller == Process.whereis(Tax.Lab.Controller), do: "lab.controller:calls:lab.authority"

    Capture.emit(s.data.run_id, "lab.store", "authority_activated", record, view(s), edge: edge)

    GenServer.reply(from, {:ok, record})
    {:noreply, s}
  end

  def handle_continue({:result, channel, envelope, parent, kind, result}, s) do
    event =
      Capture.emit(
        s.data.run_id,
        "lab.store",
        Atom.to_string(kind),
        %{
          message_id: envelope.id,
          request: envelope.request,
          before: envelope.before,
          outcome: result,
          guard_id: outcome_guard(kind, result)
        },
        view(s),
        parents: Enum.filter([parent], &is_binary/1),
        edge: "lab.sink:messages:lab.channel"
      )

    send(channel, {:store_result, self(), envelope.id, kind, result, event})
    {:noreply, s}
  end

  defp outcome_guard(:write_rejected, :invalid), do: "write-scope"
  defp outcome_guard(:write_rejected, :stale_authority), do: "exact-authority"
  defp outcome_guard(:write_rejected, :payload_conflict), do: "matching-payload"
  defp outcome_guard(:duplicate_reused, _), do: "effect-reuse"
  defp outcome_guard(_, _), do: nil
end
