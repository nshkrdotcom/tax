# Deliberately opt-in, fixed local fixture. No user-supplied remote calls.
defmodule TaxPeerFixture do
  alias Tax.Runtime.Ledger

  def run do
    a = start_peer()

    try do
      b = start_peer()

      try do
        pa = ledger(a)
        pb = ledger(b)
        {:ok, _, _} = call(a, Ledger, :command, [pa, %{"op" => "acquire", "key" => "A"}])
        {:ok, _, _} = call(b, Ledger, :command, [pb, %{"op" => "acquire", "key" => "B"}])
        %{capacity: 1, held: ["A"]} = call(a, Ledger, :snapshot, [pa])
        %{capacity: 1, held: ["B"]} = call(b, Ledger, :snapshot, [pb])
        :ok = :peer.stop(a)
        %{capacity: 1, held: ["B"]} = call(b, Ledger, :snapshot, [pb])

        IO.puts(
          "Peer fixture: two local owner probes, first peer stopped, survivor unchanged; stopped peer state unknown"
        )
      after
        stop(b)
      end
    after
      stop(a)
    end
  end

  defp start_peer do
    paths = :code.get_path() |> Enum.flat_map(fn path -> [~c"-pa", path] end)

    case :peer.start_link(%{
           connection: :standard_io,
           wait_boot: 5_000,
           args: [~c"+S", ~c"2:2" | paths]
         }) do
      {:ok, peer, _node} -> peer
      {:ok, peer} -> peer
    end
  end

  defp ledger(peer) do
    {:ok, _} = call(peer, :application, :ensure_all_started, [:elixir])
    {:ok, pid} = call(peer, GenServer, :start, [Ledger, {Tax.Core.Admission.initial(1), false}])
    pid
  end

  defp call(peer, module, function, args), do: :peer.call(peer, module, function, args, 2_000)

  defp stop(peer) do
    if Process.alive?(peer), do: :peer.stop(peer)
  catch
    :exit, _ -> :ok
  end
end

TaxPeerFixture.run()
