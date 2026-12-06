defmodule Tax.Lab.StoreLogic do
  @moduledoc "Pure per-job activation and effect transition. Exact epoch AND owner enforcement."
  @max_jobs 32
  @max_epoch 1_000_000
  def new(run), do: %{run_id: run, records: %{}, commit_count: 0, record_version: 0}

  def activate(s, job, expected, attempt, owner, payload) do
    old = s.records[job]
    epoch = if old, do: old.epoch, else: 0

    cond do
      not valid?(job, 32) or not valid?(payload, 64) or not valid?(attempt, 64) or
          not valid?(owner, 128) ->
        {:error, :invalid}

      epoch != expected or epoch >= @max_epoch ->
        {:error, :stale_authority}

      old && old.payload != payload ->
        {:error, :payload_conflict}

      is_nil(old) and map_size(s.records) >= @max_jobs ->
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
      run != s.run_id or key != scope or not valid?(scope, 32) or not valid?(payload, 64) ->
        {:error, :invalid}

      is_nil(r) or r.epoch != epoch or r.attempt_id != attempt or r.owner_incarnation != owner ->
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
  defp valid?(s, max), do: is_binary(s) and String.valid?(s) and byte_size(s) in 1..max
end
