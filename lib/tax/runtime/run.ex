defmodule Tax.Runtime.Run do
  @moduledoc "Run manifest and bounded comparison wrapper. No process handles in public records."
  alias Tax.Core.{Comparison, Session}
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.{Delivery, Experiments, Journal, Ledger, Observe}

  def manifest(session, run, epoch, kind \\ "command") do
    %{
      schema_version: "1.0.0",
      run_id: run,
      mechanism: session.card["id"],
      scenario: session.scenario,
      kind: kind,
      revision: Catalog.revision(),
      descriptor_version: session.card["version"],
      inputs: session.inputs,
      actions: if(kind == "command", do: Session.actions(session), else: []),
      started_at_ms: System.system_time(:millisecond),
      ended_at_ms: nil,
      status: "running",
      start_epoch: epoch,
      end_epoch: nil,
      observation_gap: is_nil(epoch),
      comparison: [],
      capture: nil,
      message: nil
    }
  end

  def finish(manifest, status, message, epoch, comparison \\ [], capture \\ nil) do
    %{
      manifest
      | status: status,
        message: message,
        ended_at_ms: System.system_time(:millisecond),
        end_epoch: epoch,
        observation_gap:
          manifest.observation_gap or status != "completed" or is_nil(epoch) or
            epoch != manifest.start_epoch or Enum.any?(comparison, &incomplete?/1) or
            (not is_nil(capture) and capture.dropped > 0),
        comparison: comparison,
        capture: capture
    }
  end

  defp incomplete?(comparison),
    do:
      is_nil(comparison.event_id) or comparison.status == "unknown" or
        Map.get(comparison, :missing, []) != []

  def note_epoch(nil, _), do: nil

  def note_epoch(manifest, epoch) do
    %{
      manifest
      | observation_gap:
          manifest.observation_gap or is_nil(epoch) or epoch != manifest.start_epoch
    }
  end

  @doc "Latch evidence loss for this run, independent of the selected display mode."
  def note_observation(nil, _, _), do: nil

  def note_observation(manifest, observation, previous) do
    ids = MapSet.new(observation.events, & &1.event_id)

    captured =
      if manifest.capture do
        Enum.filter(manifest.capture.event_ids, fn event ->
          event.mechanism == manifest.mechanism and event.run_id == manifest.run_id
        end)
      else
        []
      end

    lost = Enum.any?(previous.events ++ captured, &(!MapSet.member?(ids, &1.event_id)))

    missing =
      Enum.any?(observation.events, fn event ->
        event.missing_parents != [] or
          Enum.any?(event.causal_parents, &(!MapSet.member?(ids, &1)))
      end)

    manifest
    |> note_epoch(observation.epoch)
    |> Map.update!(:observation_gap, &(&1 or lost or missing))
  end

  def epoch do
    Journal.read("journal").epoch
  catch
    :exit, _ -> nil
  end

  def capture(fun) do
    Observe.begin_capture()
    {result, comparisons} = safe_execute(fun)
    {result, comparisons, Observe.end_capture()}
  end

  defp safe_execute(fun) do
    fun.()
  rescue
    _ -> {{:error, "Fixture raised before completion"}, []}
  catch
    :exit, _ -> {{:error, "Fixture process exited before completion"}, []}
  end

  def execute(session, run), do: capture(fn -> execute_fixture(session, run) end)

  defp execute_fixture(session, run) do
    case session.card["id"] do
      id when id in ["admission", "genserver"] -> admission(session, run)
      "delivery" -> delivery(session, run)
      id -> {Experiments.execute(id, run, Session.actions(session)), []}
    end
  end

  defp admission(session, run) do
    {:ok, pid} =
      Ledger.start_link(capacity: if(session.inputs, do: session.inputs.capacity, else: 2))

    try do
      compare_steps(
        session,
        run,
        pid,
        fn action -> Ledger.command(pid, action) end,
        fn -> Ledger.snapshot(pid) end,
        "Real GenServer commands completed; volatile state only"
      )
    after
      GenServer.stop(pid)
    end
  end

  defp delivery(session, run) do
    {:ok, pid} = Delivery.start_link()

    try do
      compare_steps(
        session,
        run,
        pid,
        fn action -> Delivery.command(pid, action) end,
        fn -> Delivery.snapshot(pid) end,
        "Actual gen_statem calls completed; commit evidence was fixture input"
      )
    after
      :gen_statem.stop(pid)
    end
  end

  @doc false
  def compare_steps(session, run, pid, command, probe, message) do
    id = session.card["id"]
    [initial | frames] = session.frames
    source = %{mechanism: id, run: run, owner: pid}
    fact = %{node: initial.node, label: "Initial independent state probe"}
    first = sample(source, 0, initial, probe, fact, nil, "initial")

    {result, reversed, _parent} =
      Session.actions(session)
      |> Enum.zip(frames)
      |> Enum.with_index(1)
      |> Enum.reduce_while({{:ok, message}, [first], first.event_id}, fn
        {{action, frame}, index}, {result, acc, parent} ->
          {outcome, fact} = reply_outcome(safe_command(command, action), frame)
          comparison = sample(source, index, frame, probe, fact, parent, outcome)
          next = [comparison | acc]

          if outcome in ["accepted", "expected_rejection"] do
            {:cont, {result, next, comparison.event_id}}
          else
            {:halt, {{:error, "Unexpected adapter command outcome"}, next, parent}}
          end
      end)

    {result, Enum.reverse(reversed)}
  end

  defp reply_outcome({:ok, _, %{node: node, label: label} = fact}, %{node: node})
       when is_binary(node) and is_binary(label),
       do: {"accepted", fact}

  defp reply_outcome({:ok, _, %{node: node, label: label} = fact}, _)
       when is_binary(node) and is_binary(label),
       do: {"unexpected_adapter_error", fact}

  defp reply_outcome({:error, :invalid_action}, %{outcome: "rejected"}),
    do: {"expected_rejection", nil}

  defp reply_outcome(_, _), do: {"unexpected_adapter_error", nil}

  defp safe_command(command, action) do
    command.(action)
  rescue
    _ -> {:error, :adapter_exception}
  catch
    :exit, _ -> {:error, :adapter_exit}
  end

  defp sample(source, index, frame, probe, fact, parent, outcome) do
    observed = safe_probe(probe)

    event =
      if is_map(observed) and not is_nil(fact),
        do:
          Observe.emit(source.mechanism, source.run, fact.node, fact.label, observed,
            owner: source.owner,
            causal_parents: List.wrap(parent)
          ),
        else: nil

    comparison = Comparison.compare(frame.state, observed)

    Map.merge(comparison, %{
      index: index,
      command_outcome: outcome,
      sample_status: if(is_map(observed), do: "sampled", else: "unavailable"),
      event_id: if(is_map(event), do: event.event_id, else: nil)
    })
  end

  defp safe_probe(probe) do
    probe.()
  rescue
    _ -> nil
  catch
    :exit, _ -> nil
  end
end
