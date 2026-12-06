# Local stdin control only. Start in dev; never expose this as an endpoint.
# mix run --no-halt scripts/live_fixture.exs
alias Tax.Runtime.Journal
IO.puts("TAX_FIXTURE_READY")

Stream.repeatedly(fn -> IO.gets("") end)
|> Enum.reduce_while(nil, fn
  "STOP\n", _ ->
    IO.inspect(Supervisor.terminate_child(Tax.Supervisor, Journal), label: "TAX_STOP")
    {:cont, nil}

  "START\n", _ ->
    IO.inspect(Supervisor.restart_child(Tax.Supervisor, Journal), label: "TAX_START")
    {:cont, nil}

  "QUIT\n", _ ->
    {:halt, nil}

  :eof, _ ->
    {:halt, nil}

  _, _ ->
    {:cont, nil}
end)

System.halt(0)
