defmodule Tax.Lab.Storage do
  @moduledoc "Single-writer, same-directory synced file replacement; not power-loss durability."
  alias Tax.Lab.StoreLogic
  alias Tax.Runtime.Observe
  @max_bytes 262_144
  @test_faults Application.compile_env(:tax, :lab_test_faults, false)

  def create(run) do
    # No browser-controlled paths. Fresh VM/run namespaces are never auto-recovered.
    root = Application.get_env(:tax, :lab_storage_root, System.tmp_dir!())
    dir = Path.join(root, "tax-atlas-" <> Observe.vm_id())
    path = Path.join(dir, run <> ".json")

    with :ok <- File.mkdir_p(dir),
         false <- File.exists?(path),
         :ok <- write(path, StoreLogic.new(run)) do
      {:ok, path}
    else
      true -> {:error, :existing_namespace}
      {:error, _} = error -> error
    end
  end

  def write(path, state) do
    bytes = Jason.encode!(%{schema_version: "1.0.0", state: state})
    temp = path <> ".tmp-" <> Observe.run_id()

    if byte_size(bytes) > @max_bytes do
      {:error, :record_too_large}
    else
      try do
        with {:ok, io} <- File.open(temp, [:write, :binary, :exclusive]) do
          result =
            try do
              with :ok <- storage_step(:write, fn -> IO.binwrite(io, bytes) end),
                   do: storage_step(:sync, fn -> :file.sync(io) end)
            rescue
              _ -> {:error, :write_failed}
            end

          closed = File.close(io)
          closed = if closed == :ok, do: storage_step(:close, fn -> :ok end), else: closed

          with :ok <- result,
               :ok <- closed,
               do: storage_step(:rename, fn -> File.rename(temp, path) end)
        end
      after
        # Never remove the authoritative target or promote an orphan temp.
        File.rm(temp)
      end
    end
  end

  # Deterministic test errors at the acknowledgement boundary, not a claim
  # about physical crash atomicity. Test-only and never a browser argument.
  if @test_faults do
    defp storage_step(step, operation) do
      if Application.get_env(:tax, :lab_test_storage_fault) == step,
        do: {:error, :injected_storage_failure},
        else: operation.()
    end
  else
    defp storage_step(_step, operation), do: operation.()
  end

  def read(path, run) do
    with {:ok, %{type: :regular, size: size}} when size <= @max_bytes <- File.lstat(path),
         {:ok, bytes} when byte_size(bytes) <= @max_bytes <- File.read(path),
         {:ok,
          %{
            "schema_version" => "1.0.0",
            "state" => %{
              "run_id" => ^run,
              "records" => records,
              "commit_count" => count,
              "record_version" => version
            }
          }} <- Jason.decode(bytes),
         true <-
           is_map(records) and map_size(records) <= 32 and is_integer(count) and count >= 0 and
             is_integer(version) and version >= count,
         {:ok, decoded} <- decode_records(records),
         true <- count == Enum.count(decoded, fn {_, r} -> not is_nil(r.effect) end),
         true <- version == Enum.sum(Enum.map(decoded, fn {_, r} -> r.epoch end)) + count do
      {:ok, %{run_id: run, records: decoded, commit_count: count, record_version: version}}
    else
      _ -> {:error, :invalid_or_unavailable_record}
    end
  end

  defp decode_records(records) do
    Enum.reduce_while(records, {:ok, %{}}, fn {key, record}, {:ok, acc} ->
      case decode_record(key, record) do
        {:ok, r} -> {:cont, {:ok, Map.put(acc, key, r)}}
        _ -> {:halt, {:error, :invalid_record}}
      end
    end)
  end

  defp decode_record(key, %{
         "scope" => key,
         "operation_key" => key,
         "epoch" => epoch,
         "attempt_id" => attempt,
         "owner_incarnation" => owner,
         "payload" => payload,
         "effect" => effect
       }) do
    if valid?(key, 32) and valid?(payload, 64) and valid?(attempt, 64) and valid?(owner, 128) and
         is_integer(epoch) and epoch in 1..1_000_000 do
      with {:ok, decoded} <- decode_effect(effect, key, payload, epoch) do
        {:ok,
         %{
           scope: key,
           operation_key: key,
           epoch: epoch,
           attempt_id: attempt,
           owner_incarnation: owner,
           payload: payload,
           effect: decoded
         }}
      end
    else
      {:error, :invalid_record}
    end
  end

  defp decode_record(_, _), do: {:error, :invalid_record}

  defp decode_effect(nil, _, _, _), do: {:ok, nil}

  defp decode_effect(
         %{
           "operation_key" => key,
           "payload" => payload,
           "result" => result,
           "epoch" => epoch,
           "attempt_id" => attempt,
           "owner_incarnation" => owner
         },
         key,
         payload,
         active
       ) do
    if result == "applied:" <> payload and is_integer(epoch) and epoch in 1..active and
         valid?(attempt, 64) and valid?(owner, 128) do
      {:ok,
       %{
         operation_key: key,
         payload: payload,
         result: result,
         epoch: epoch,
         attempt_id: attempt,
         owner_incarnation: owner
       }}
    else
      {:error, :invalid_effect}
    end
  end

  defp decode_effect(_, _, _, _), do: {:error, :invalid_effect}
  defp valid?(v, max), do: is_binary(v) and String.valid?(v) and byte_size(v) in 1..max
end
