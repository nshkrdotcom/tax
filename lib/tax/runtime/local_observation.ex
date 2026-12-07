defmodule Tax.Runtime.LocalObservation do
  @moduledoc "Opt-in bounded local read seam; no remote transport or arbitrary process access."
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.Journal

  @doc "Read a bounded journal prefix using the caller's configured local observation token."
  def read(token, mechanism, run, limit \\ 64) do
    secret = Application.get_env(:tax, :local_observation_token)

    with true <- authorized?(secret, token),
         true <- is_binary(mechanism) and not is_nil(Catalog.get(mechanism)),
         true <- is_binary(run) and byte_size(run) in 1..64,
         true <- is_integer(limit) and limit in 1..64 do
      history = Journal.read(mechanism, run)
      events = Enum.take(history.events, -limit)

      {:ok,
       Map.merge(history, %{
         events: events,
         omitted_by_read_limit: length(history.events) - length(events)
       })}
    else
      _ -> {:error, :disabled_unauthorized_or_invalid}
    end
  catch
    :exit, _ -> {:error, :journal_unavailable}
  end

  defp authorized?(secret, token) when is_binary(secret) and is_binary(token) do
    byte_size(secret) in 16..256 and byte_size(token) in 16..256 and
      :crypto.hash_equals(:crypto.hash(:sha256, secret), :crypto.hash(:sha256, token))
  end

  defp authorized?(_, _), do: false
end
