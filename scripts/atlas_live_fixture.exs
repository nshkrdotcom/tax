# Isolated host QC only. Fixed stdin commands; never exposed through a route.
alias Tax.Atlas.{Capture, Descriptor, Self}
alias Tax.Lab.{Channel, Controller, Pool, Store}
alias Tax.Runtime.Observe

Application.put_env(:tax, :lab_enabled, true)
Application.put_env(:tax, :lab_storage_root, System.fetch_env!("TAX_ATLAS_QC_STORAGE"))
endpoint = Application.fetch_env!(:tax, TaxWeb.Endpoint)
Application.put_env(:tax, TaxWeb.Endpoint, Keyword.put(endpoint, :server, true))
{:ok, _} = Application.ensure_all_started(:tax)
IO.puts("TAX_FIXTURE_READY")

Stream.repeatedly(fn -> IO.gets("") end)
|> Enum.reduce_while(nil, fn line, saved ->
  case line do
    :eof ->
      {:halt, saved}

    "QUIT\n" ->
      {:halt, saved}

    "STATUS\n" ->
      status = %{
        controller: Self.safe(fn -> Controller.snapshot() end),
        pool: Self.safe(fn -> Pool.snapshot() end),
        store: Self.safe(fn -> Store.snapshot() end),
        channel: Self.safe(fn -> Channel.snapshot() end),
        capture: Self.safe(fn -> Capture.read() |> Map.drop([:records, :baseline]) end),
        runs: DynamicSupervisor.count_children(Tax.Lab.Runs)
      }

      IO.puts("TAX_STATUS " <> Jason.encode!(status))
      {:cont, saved}

    "SAVE\n" ->
      request = %{
        "schema_version" => "1.0.0",
        "command_id" => Observe.run_id(),
        "expected_context" => %{
          "vm_id" => Observe.vm_id(),
          "descriptor_revision" => Descriptor.revision(),
          "run_id" => Controller.snapshot().run_id
        },
        "target" => %{
          "logical_id" => "lab.pool",
          "expected_incarnation_id" => Observe.incarnation(Process.whereis(Pool))
        },
        "name" => "set_capacity",
        "args" => %{"value" => 1},
        "confirmed" => true
      }

      IO.puts("TAX_SAVED")
      {:cont, request}

    "STALE\n" ->
      result = Controller.command(saved)
      IO.puts("TAX_STALE " <> inspect(result))
      {:cont, saved}

    "RESTART_CAPTURE\n" ->
      pid = Process.whereis(Capture)
      ref = Process.monitor(pid)
      Process.exit(pid, :kill)

      receive do
        {:DOWN, ^ref, :process, ^pid, _} -> IO.puts("TAX_CAPTURE_STOPPED")
      after
        2000 -> IO.puts("TAX_CAPTURE_TIMEOUT")
      end

      {:cont, saved}

    _ ->
      IO.puts("TAX_UNSUPPORTED")
      {:cont, saved}
  end
end)
