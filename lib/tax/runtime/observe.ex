defmodule Tax.Runtime.Observe do
  @moduledoc "Versioned local instrumentation. Bounded fields, explicit correlation, no arbitrary tracing."
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.Journal

  @budget 64
  @fields ~w(capacity held phase attempts evidence sum changed owner_matches mailbox_len head retained evicted i)a
  @ids ~w(admission genserver delivery task supervisor registry pubsub journal liveview)

  def run_id, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)

  def boot do
    :persistent_term.put({__MODULE__, :boot}, run_id())
  end

  def vm_id, do: :persistent_term.get({__MODULE__, :boot}, "uninitialized")

  def incarnation(pid) when is_pid(pid) do
    boot = :persistent_term.get({__MODULE__, :boot}, "uninitialized")

    :crypto.hash(:sha256, :erlang.term_to_binary({boot, pid}))
    |> Base.url_encode64(padding: false)
  end

  def begin_capture,
    do:
      Process.put({__MODULE__, :capture}, %{attempted: 0, accepted: 0, dropped: 0, event_ids: []})

  def end_capture, do: Process.delete({__MODULE__, :capture})

  # tax:source observe
  def emit(mechanism, run_id, node, label, fields \\ %{}, opts \\ []) do
    with :ok <- reserve(),
         true <- valid?(mechanism, run_id, node, label, fields),
         true <- valid_options?(opts),
         %{} = event <- append(mechanism, run_id, node, label, fields, opts) do
      count(:accepted)
      remember(event)
      :telemetry.execute([:tax, :observation, :accepted], %{count: 1}, event)
      event
    else
      _ ->
        count(:dropped)
        {:error, :observation_unavailable}
    end
  end

  defp append(mechanism, run_id, node, label, fields, opts) do
    :telemetry.execute([:tax, :observation], %{count: 1}, %{mechanism: mechanism})
    card = Catalog.get(mechanism)

    anchor_id =
      if Keyword.get(opts, :shared, false), do: "shared", else: anchor(mechanism, run_id)

    source = Enum.find(card["sources"], &(&1["id"] == anchor_id))
    owner = Keyword.get(opts, :owner, self())

    Journal.append(%{
      mechanism: mechanism,
      run_id: run_id,
      node: node,
      label: label,
      fields: fields,
      revision: Catalog.revision(),
      observer: "tax adapter",
      source: "curated",
      causal_parents: Keyword.get(opts, :causal_parents, []),
      descriptor_version: card["version"],
      instrumentation_version: "1.0.0",
      source_anchor: anchor_id,
      source_sha256: source && source["sha256"],
      instance:
        if(run_id == "shared-ledger" or Keyword.get(opts, :shared, false),
          do: "shared-ledger",
          else: mechanism <> ":" <> run_id
        ),
      role: if(Keyword.has_key?(opts, :owner), do: "local_owner", else: "adapter_observer"),
      incarnation: incarnation(owner),
      observer_incarnation: incarnation(self())
    })
  catch
    :exit, _ -> {:error, :observation_unavailable}
  end

  defp valid?(mechanism, run, node, label, fields) do
    mechanism in @ids and is_binary(run) and byte_size(run) in 1..64 and
      is_binary(label) and byte_size(label) <= 256 and is_map(fields) and
      Enum.any?(Catalog.get(mechanism)["nodes"], &(&1["id"] == node)) and
      Enum.all?(fields, fn {key, value} -> key in @fields and safe_value?(value) end)
  end

  defp valid_options?(opts) do
    parents = Keyword.get(opts, :causal_parents, [])

    is_pid(Keyword.get(opts, :owner, self())) and is_list(parents) and
      length(parents) <= 8 and Enum.all?(parents, &(is_binary(&1) and byte_size(&1) <= 96))
  end

  defp safe_value?(v) when is_integer(v), do: v >= 0 and v <= 9_007_199_254_740_991
  defp safe_value?(v) when is_boolean(v), do: true
  defp safe_value?(v) when is_binary(v), do: byte_size(v) <= 64

  defp safe_value?(v) when is_list(v),
    do: length(v) <= 16 and Enum.all?(v, &(is_binary(&1) and byte_size(&1) <= 64))

  defp safe_value?(_), do: false

  defp reserve do
    case Process.get({__MODULE__, :capture}) do
      nil ->
        :ok

      stats ->
        count(:attempted)
        if stats.attempted < @budget, do: :ok, else: :budget_exhausted
    end
  end

  defp remember(event) do
    if stats = Process.get({__MODULE__, :capture}) do
      ref = Map.take(event, [:mechanism, :run_id, :event_id])
      Process.put({__MODULE__, :capture}, %{stats | event_ids: [ref | stats.event_ids]})
    end
  end

  defp count(key) do
    if stats = Process.get({__MODULE__, :capture}) do
      Process.put({__MODULE__, :capture}, Map.update!(stats, key, &(&1 + 1)))
    end
  end

  defp anchor(id, "shared-ledger") when id in ["admission", "genserver"], do: "heartbeat"
  defp anchor(id, _) when id in ["admission", "genserver"], do: "ledger"
  defp anchor("delivery", _), do: "statem"
  defp anchor(id, _), do: id
end
