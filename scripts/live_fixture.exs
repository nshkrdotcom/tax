# Local stdin control only. Start in dev; never expose this as an endpoint.
# mix run --no-start --no-halt scripts/live_fixture.exs
alias Tax.Runtime.{Journal, Observe}

endpoint = Application.fetch_env!(:tax, TaxWeb.Endpoint)
Application.put_env(:tax, TaxWeb.Endpoint, Keyword.put(endpoint, :server, true))
{:ok, _} = Application.ensure_all_started(:tax)

{:ok, control} = Agent.start_link(fn -> %{armed: nil, barrier: nil, fillers: []} end)

# Synchronous telemetry runs in the actual emitting adapter worker, after the
# journal accepted a real event. Only this process-local harness attaches it.
:ok =
  :telemetry.attach(
    "tax-local-barrier",
    [:tax, :observation, :accepted],
    fn _, _, event, agent ->
      worker = self()

      held =
        Agent.get_and_update(agent, fn state ->
          if state.armed == event.mechanism and event.run_id != "shared-ledger" do
            barrier = %{worker: worker, run: event.run_id, event: event.event_id}
            {true, %{state | armed: nil, barrier: barrier}}
          else
            {false, state}
          end
        end)

      if held do
        IO.puts("TAX_BARRIER " <> event.run_id <> " " <> event.event_id)

        receive do
          :tax_release -> :ok
        after
          30_000 -> IO.puts("TAX_BARRIER_EXPIRED")
        end
      end
    end,
    control
  )

IO.puts("TAX_FIXTURE_READY")

Stream.repeatedly(fn -> IO.gets("") end)
|> Enum.reduce_while(nil, fn line, _ ->
  case line do
    :eof ->
      {:halt, nil}

    "QUIT\n" ->
      {:halt, nil}

    _ ->
      case String.split(String.trim(line)) do
        ["ARM", id] ->
          Agent.update(control, &%{&1 | armed: id, barrier: nil})
          IO.puts("TAX_ARMED " <> id)

        ["RELEASE"] ->
          if barrier = Agent.get(control, & &1.barrier), do: send(barrier.worker, :tax_release)
          IO.puts("TAX_RELEASED")

        ["STATUS"] ->
          state = Agent.get(control, & &1)
          barrier = state.barrier
          alive = barrier != nil and Process.alive?(barrier.worker)
          children = length(Task.Supervisor.children(Tax.TaskSupervisor))
          IO.puts("TAX_STATUS " <> Jason.encode!(%{alive: alive, children: children}))

        ["STOP"] ->
          IO.inspect(Supervisor.terminate_child(Tax.Supervisor, Journal), label: "TAX_STOP")

        ["START"] ->
          IO.inspect(Supervisor.restart_child(Tax.Supervisor, Journal), label: "TAX_START")

        ["EVICT"] ->
          run = Observe.run_id()
          for i <- 1..256, do: Observe.emit("journal", run, "ingest", "Eviction fixture", %{i: i})
          IO.puts("TAX_EVICTED")

        ["SATURATE"] ->
          fillers =
            for _ <- 1..16 do
              {:ok, pid} = Task.Supervisor.start_child(Tax.TaskSupervisor, fn ->
                receive do
                  :tax_release -> :ok
                end
              end)

              pid
            end

          Agent.update(control, &%{&1 | fillers: fillers})
          IO.puts("TAX_SATURATED")

        ["DRAIN"] ->
          fillers = Agent.get_and_update(control, &{&1.fillers, %{&1 | fillers: []}})
          Enum.each(fillers, &Task.Supervisor.terminate_child(Tax.TaskSupervisor, &1))
          IO.puts("TAX_DRAINED")

        _ ->
          IO.puts("TAX_UNKNOWN_CONTROL")
      end

      {:cont, nil}
  end
end)

System.halt(0)
