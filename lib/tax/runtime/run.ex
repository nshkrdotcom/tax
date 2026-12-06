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
            epoch != manifest.start_epoch or Enum.any?(comparison, &is_nil(&1.event_id)) or
            (not is_nil(capture) and capture.dropped > 0),
        comparison: comparison,
        capture: capture
    }
  end

  def note_epoch(nil, _), do: nil

  def note_epoch(manifest, epoch) do
    %{
      manifest
      | observation_gap:
          manifest.observation_gap or is_nil(epoch) or epoch != manifest.start_epoch
    }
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
      result =
        compare_steps(session, run, pid, fn action -> Ledger.command(pid, action) end, fn ->
          Ledger.snapshot(pid)
        end)

      {{:ok, "Real GenServer commands completed; volatile state only"}, result}
    after
      GenServer.stop(pid)
    end
  end

  defp delivery(session, run) do
    {:ok, pid} = Delivery.start_link()

    try do
      result =
        compare_steps(session, run, pid, fn action -> Delivery.command(pid, action) end, fn ->
          Delivery.snapshot(pid)
        end)

      {{:ok, "Actual gen_statem calls completed; commit evidence was fixture input"}, result}
    after
      :gen_statem.stop(pid)
    end
  end

  defp compare_steps(session, run, pid, command, probe) do
    id = session.card["id"]
    [initial | frames] = session.frames

    first =
      sample(
        id,
        run,
        0,
        initial,
        probe,
        initial.node,
        "Initial independent state probe",
        pid,
        nil
      )

    {rest, _} =
      Session.actions(session)
      |> Enum.zip(frames)
      |> Enum.with_index(1)
      |> Enum.map_reduce(first.event_id, fn {{action, frame}, index}, parent ->
        # Wait for the command reply before a separate call to the same owner.
        # The reply's state is deliberately not used as the conformance oracle.
        {:ok, _reply_state, fact} = command.(action)
        comparison = sample(id, run, index, frame, probe, fact.node, fact.label, pid, parent)
        {comparison, comparison.event_id}
      end)

    [first | rest]
  end

  defp sample(id, run, index, frame, probe, node, label, pid, parent) do
    observed = safe_probe(probe)

    event =
      if is_map(observed),
        do:
          Observe.emit(id, run, node, label, observed,
            owner: pid,
            causal_parents: List.wrap(parent)
          ),
        else: nil

    comparison = Comparison.compare(frame.state, observed)

    Map.merge(comparison, %{
      index: index,
      event_id: if(is_map(event), do: event.event_id, else: nil)
    })
  end

  defp safe_probe(probe) do
    probe.()
  catch
    :exit, _ -> nil
  end
end
