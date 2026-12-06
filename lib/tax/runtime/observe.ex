defmodule Tax.Runtime.Observe do
  @moduledoc "Curated instrumentation. No arbitrary tracing or user payload capture."
  alias Tax.Runtime.Journal

  def run_id, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
  # tax:source observe
  def emit(mechanism, run_id, node, label, fields \\ %{}) do
    :telemetry.execute([:tax, :observation], %{count: 1}, %{mechanism: mechanism})

    Journal.append(%{
      mechanism: mechanism,
      run_id: run_id,
      node: node,
      label: label,
      fields: fields,
      revision: "curated-spike-v1",
      observer: "tax adapter",
      causal_parents: [],
      source: "curated",
      descriptor_version: "1.0.0",
      source_anchor: anchor(mechanism, run_id)
    })
  catch
    :exit, _ -> {:error, :observation_unavailable}
  end

  defp anchor(id, "shared-ledger") when id in ["admission", "genserver"], do: "heartbeat"
  defp anchor(id, _) when id in ["admission", "genserver"], do: "ledger"
  defp anchor("delivery", _), do: "statem"

  defp anchor(id, _)
       when id in ["task", "supervisor", "registry", "pubsub", "journal", "liveview"], do: id

  defp anchor(_, _), do: nil
end
