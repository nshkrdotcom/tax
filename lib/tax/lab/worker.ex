defmodule Tax.Lab.Worker do
  @moduledoc "Actual attempt state machine. Timeout retains permit and uncertainty."
  @behaviour :gen_statem
  alias Tax.Atlas.Capture
  alias Tax.Lab.{Channel, Pool, Store}
  alias Tax.Runtime.Observe
  def name("a"), do: Tax.Lab.WorkerA
  def name("b"), do: Tax.Lab.WorkerB

  def start_link({run, worker}),
    do: :gen_statem.start_link({:local, name(worker)}, __MODULE__, {run, worker}, [])

  def child_spec({_, worker} = args),
    do: %{id: name(worker), start: {__MODULE__, :start_link, [args]}, shutdown: :brutal_kill}

  defp address(pid) when is_pid(pid), do: pid
  defp address(worker), do: name(worker)
  def snapshot(worker), do: :gen_statem.call(address(worker), :snapshot, 250)

  def grant(worker, run, record),
    do: :gen_statem.call(address(worker), {:grant, run, record}, 500)

  def dispatch(worker, job), do: :gen_statem.call(address(worker), {:dispatch, job}, 500)
  def reconcile(worker, job), do: :gen_statem.call(address(worker), {:reconcile, job}, 500)
  @impl true
  def callback_mode, do: :handle_event_function
  @impl true
  def init({run, worker}),
    do:
      {:ok, :idle, %{run_id: run, worker_id: worker, grant: nil, message_id: nil, result: nil},
       [{:next_event, :internal, :started}]}

  defp view(phase, data), do: Map.put(data, :phase, phase)

  defp report(phase, data, kind, fields, parent \\ nil),
    do:
      Capture.emit(data.run_id, "lab.worker-" <> data.worker_id, kind, fields, view(phase, data),
        parents: Enum.filter([parent], &is_binary/1),
        edge: event_edge(kind, data.worker_id)
      )

  defp event_edge(kind, worker) when kind in ["attempt_reconciled", "reconcile_unresolved"],
    do: "lab.worker-#{worker}:reads:lab.store"

  defp event_edge("request_sent", worker), do: "lab.worker-#{worker}:messages:lab.channel"

  defp event_edge(kind, worker) when kind in ["reply_observed", "outcome_unknown"],
    do: "lab.channel:messages:lab.worker-#{worker}"

  defp event_edge(_, _), do: nil

  @impl true
  def handle_event(:internal, :started, :idle, d) do
    if Capture.read().run_id == d.run_id, do: report(:idle, d, "worker_restarted", %{})
    :keep_state_and_data
  catch
    :exit, _ -> :keep_state_and_data
  end

  def handle_event({:call, from}, :snapshot, phase, d),
    do: {:keep_state_and_data, [{:reply, from, view(phase, d)}]}

  def handle_event({:call, from}, {:grant, run, record}, phase, %{run_id: run} = d)
      when phase in [:idle, :done, :rejected] do
    if record.owner_incarnation == Observe.incarnation(self()) do
      next = %{d | grant: record, message_id: nil, result: nil}
      {caller, _} = from

      edge =
        if caller == Process.whereis(Tax.Lab.Controller),
          do: "lab.controller:calls:lab.worker-#{d.worker_id}"

      Capture.emit(
        d.run_id,
        "lab.worker-" <> d.worker_id,
        "job_admitted",
        %{attempt_id: record.attempt_id},
        view(:admitted, next),
        edge: edge
      )

      {:next_state, :admitted, next, [{:reply, from, :ok}]}
    else
      {:keep_state_and_data, [{:reply, from, {:error, :wrong_owner}}]}
    end
  end

  def handle_event({:call, from}, {:dispatch, job}, :admitted, %{grant: %{scope: job} = g} = d) do
    id = Observe.run_id()
    next = %{d | message_id: id}

    request =
      g
      |> Map.take([:scope, :operation_key, :epoch, :attempt_id, :owner_incarnation, :payload])
      |> Map.put(:run_id, d.run_id)

    {caller, _} = from

    edge =
      if caller == Process.whereis(Tax.Lab.Controller),
        do: "lab.controller:calls:lab.worker-#{d.worker_id}"

    received =
      Capture.emit(
        d.run_id,
        "lab.worker-" <> d.worker_id,
        "dispatch_received",
        %{message_id: id, grant: g},
        view(:admitted, d),
        edge: edge
      )

    parent = report(:running, next, "request_sent", %{message_id: id}, received)
    Channel.submit(%{id: id, pid: self(), worker: d.worker_id, request: request}, parent)

    {:next_state, :running, next,
     [{:reply, from, :ok}, {:state_timeout, Application.get_env(:tax, :lab_timeout, 5_000), id}]}
  end

  def handle_event(:state_timeout, id, :running, %{message_id: id} = d) do
    report(:unknown, d, "attempt_timeout", %{message_id: id})
    {:next_state, :unknown, d}
  end

  def handle_event(:info, {:lab_unknown, id, parent}, phase, %{message_id: id} = d)
      when phase in [:running, :unknown] do
    report(:unknown, d, "outcome_unknown", %{message_id: id}, parent)
    {:next_state, :unknown, d}
  end

  def handle_event(
        :info,
        {:lab_reply, channel, id, kind, result, parent},
        phase,
        %{message_id: id} = d
      )
      when phase in [:running, :unknown] do
    if channel == Process.whereis(Channel) and matching_reply?(kind, result, d.grant) do
      terminal = if kind == :write_rejected, do: :rejected, else: :done
      finish(terminal, d, result, "reply_observed", parent)
    else
      :keep_state_and_data
    end
  end

  def handle_event({:call, from}, {:reconcile, job}, :unknown, %{grant: %{scope: job} = g} = d) do
    case Store.lookup_evidence(d.run_id, job) do
      {effect, event} when is_map(effect) ->
        if matching_reply?(:duplicate_reused, effect, g) do
          {:next_state, phase, next} = finish(:done, d, effect, "attempt_reconciled", event)
          {:next_state, phase, next, [{:reply, from, :ok}]}
        else
          report(
            :unknown,
            d,
            "reconcile_unresolved",
            %{message_id: d.message_id, reason: :nonmatching_effect},
            event
          )

          {:keep_state_and_data, [{:reply, from, {:error, :still_unknown}}]}
        end

      {nil, event} ->
        report(
          :unknown,
          d,
          "reconcile_unresolved",
          %{message_id: d.message_id, reason: :no_effect_at_lookup},
          event
        )

        {:keep_state_and_data, [{:reply, from, {:error, :still_unknown}}]}

      _ ->
        {:keep_state_and_data, [{:reply, from, {:error, :still_unknown}}]}
    end
  catch
    :exit, _ -> {:keep_state_and_data, [{:reply, from, {:error, :still_unknown}}]}
  end

  def handle_event({:call, from}, _, _, _),
    do: {:keep_state_and_data, [{:reply, from, {:error, :invalid_phase}}]}

  def handle_event(_, _, _, _), do: :keep_state_and_data

  @doc "A definitive success must match the logical effect; a new commit also matches its attempt."
  def matching_reply?(:effect_committed, result, grant) do
    matching_reply?(:duplicate_reused, result, grant) and
      result[:epoch] == grant.epoch and result[:attempt_id] == grant.attempt_id and
      result[:owner_incarnation] == grant.owner_incarnation
  end

  def matching_reply?(:duplicate_reused, result, grant) when is_map(result),
    do:
      result[:operation_key] == grant.operation_key and result[:payload] == grant.payload and
        result[:result] == "applied:" <> grant.payload

  def matching_reply?(:write_rejected, reason, _grant),
    do: reason in [:invalid, :stale_authority, :payload_conflict]

  def matching_reply?(_, _, _), do: false

  defp finish(phase, d, result, kind, parent) do
    next = %{d | result: result}
    report(phase, next, kind, %{message_id: d.message_id, grant: d.grant, result: result}, parent)
    Pool.release(d.run_id, d.grant.attempt_id, self())

    if controller = Process.whereis(Tax.Lab.Controller),
      do: send(controller, {:lab_terminal, d.run_id, d.grant.scope, d.grant.attempt_id, phase})

    {:next_state, phase, next}
  end
end
