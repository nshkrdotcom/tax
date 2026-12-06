defmodule Tax.Lab.StoreLogic do
  @moduledoc "Pure per-job activation and effect transition. Exact epoch AND owner enforcement."
  @max_jobs 32
  @max_epoch 1_000_000
  def new(run), do: %{run_id: run, records: %{}, commit_count: 0, record_version: 0}

  def activate(s, job, expected, attempt, owner, payload) do
    old = s.records[job]
    epoch = if old, do: old.epoch, else: 0

    cond do
      not valid_activation?(job, attempt, owner, payload) ->
        {:error, :invalid}

      not current_epoch?(epoch, expected) ->
        {:error, :stale_authority}

      old && old.payload != payload ->
        {:error, :payload_conflict}

      at_capacity?(old, s.records) ->
        {:error, :capacity}

      true ->
        record = %{
          scope: job,
          operation_key: job,
          epoch: epoch + 1,
          attempt_id: attempt,
          owner_incarnation: owner,
          payload: payload,
          effect: if(old, do: old.effect, else: nil)
        }

        {:ok,
         %{s | records: Map.put(s.records, job, record), record_version: s.record_version + 1},
         record}
    end
  end

  def commit(s, %{
        run_id: run,
        scope: scope,
        operation_key: key,
        epoch: epoch,
        attempt_id: attempt,
        owner_incarnation: owner,
        payload: payload
      }) do
    r = s.records[scope]

    cond do
      not valid_write?(s, run, scope, key, payload) ->
        {:error, :invalid}

      not authorized?(r, epoch, attempt, owner) ->
        {:error, :stale_authority}

      r.payload != payload ->
        {:error, :payload_conflict}

      r.effect != nil ->
        {:ok, s, :duplicate_reused, r.effect}

      true ->
        effect = %{
          operation_key: key,
          payload: payload,
          result: "applied:" <> payload,
          epoch: epoch,
          attempt_id: attempt,
          owner_incarnation: owner
        }

        next = %{
          s
          | records: Map.put(s.records, scope, %{r | effect: effect}),
            commit_count: s.commit_count + 1,
            record_version: s.record_version + 1
        }

        {:ok, next, :effect_committed, effect}
    end
  end

  def commit(_, _), do: {:error, :invalid}

  defp current_epoch?(epoch, expected), do: epoch == expected and epoch < @max_epoch

  defp at_capacity?(old, records), do: is_nil(old) and map_size(records) >= @max_jobs

  defp valid_activation?(job, attempt, owner, payload),
    do: valid?(job, 32) and valid?(payload, 64) and valid?(attempt, 64) and valid?(owner, 128)

  defp valid_write?(s, run, scope, key, payload),
    do: run == s.run_id and key == scope and valid?(scope, 32) and valid?(payload, 64)

  defp authorized?(
         %{epoch: epoch, attempt_id: attempt, owner_incarnation: owner},
         epoch,
         attempt,
         owner
       ),
       do: true

  defp authorized?(_, _, _, _), do: false

  defp valid?(s, max), do: is_binary(s) and String.valid?(s) and byte_size(s) in 1..max
end
