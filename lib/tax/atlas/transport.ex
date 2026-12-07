defmodule Tax.Atlas.Transport do
  @moduledoc "Exact JSON budgets at the atlas delivery boundary; no silent truncation."
  @frame_bytes 1024 * 1024
  @export_bytes 5 * 1024 * 1024

  def frame(nil), do: nil

  def frame(frame) do
    case Jason.encode(frame) do
      {:ok, bytes} when byte_size(bytes) <= @frame_bytes ->
        frame

      _ ->
        frame
        |> Map.take([:schema_version, :frame_id, :frame_seq, :context, :mode])
        |> Map.merge(%{
          provenance: "declared",
          consistent_cut: false,
          instances: %{},
          events: [],
          metrics: [],
          quality: %{status: "Frame unavailable: encoded sample exceeds transport budget"}
        })
    end
  end

  def export(capture) do
    response = %{ok: true, capture: capture}

    case Jason.encode(response) do
      {:ok, bytes} when byte_size(bytes) <= @export_bytes -> response
      _ -> %{ok: false, message: "Capture unavailable: export exceeds transport budget"}
    end
  end
end
