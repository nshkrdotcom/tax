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
  def grant(worker, record), do: :gen_statem.call(address(worker), {:grant, record}, 500)
  def dispatch(worker, job), do: :gen_statem.call(address(worker), {:dispatch, job}, 500)
  def reconcile(worker, job), do: :gen_statem.call(address(worker), {:reconcile, job}, 500)
  @impl true
  def callback_mode, do: :handle_event_function
  @impl true
  def init({run, worker}),
    do: {:ok, :idle, %{run_id: run, worker_id: worker, grant: nil, message_id: nil, result: nil}}

  defp view(phase, data), do: Map.put(data, :phase, phase)

  defp report(phase, data, kind, fields, parent \\ nil),
    do:
      Capture.emit(data.run_id, "lab.worker-" <> data.worker_id, kind, fields, view(phase, data),
        parents: Enum.filter([parent], &is_binary/1)
      )

  @impl true
  def handle_event({:call, from}, :snapshot, phase, d),
    do: {:keep_state_and_data, [{:reply, from, view(phase, d)}]}

  def handle_event({:call, from}, {:grant, record}, phase, d)
      when phase in [:idle, :done, :rejected] do
    if record.owner_incarnation == Observe.incarnation(self()) do
      next = %{d | grant: record, message_id: nil, result: nil}
      report(:admitted, next, "job_admitted", %{attempt_id: record.attempt_id})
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

    parent = report(:running, next, "request_sent", %{message_id: id})
    Channel.submit(%{id: id, pid: self(), worker: d.worker_id, request: request}, parent)

    {:next_state, :running, next,
     [{:reply, from, :ok}, {:state_timeout, Application.get_env(:tax, :lab_timeout, 5_000), id}]}
  end

  def handle_event(:state_timeout, id, :running, %{message_id: id} = d) do
    report(:unknown, d, "attempt_timeout", %{message_id: id})
    {:next_state, :unknown, d}
  end

  def handle_event(:info, {:lab_unknown, id}, phase, %{message_id: id} = d)
      when phase in [:running, :unknown] do
    report(:unknown, d, "outcome_unknown", %{message_id: id})
    {:next_state, :unknown, d}
  end

  def handle_event(
        :info,
        {:lab_reply, channel, id, kind, result, parent},
        phase,
        %{message_id: id} = d
      )
      when phase in [:running, :unknown] do
    if channel == Process.whereis(Channel) and
         kind in [:effect_committed, :duplicate_reused, :write_rejected] do
      terminal = if kind == :write_rejected, do: :rejected, else: :done
      finish(terminal, d, result, "reply_observed", parent)
    else
      :keep_state_and_data
    end
  end

  def handle_event({:call, from}, {:reconcile, job}, :unknown, %{grant: %{scope: job} = g} = d) do
    case Store.lookup(job) do
      %{operation_key: key, payload: payload} = effect
      when key == g.operation_key and payload == g.payload ->
        case finish(:done, d, effect, "attempt_reconciled", nil) do
          {:next_state, phase, next} -> {:next_state, phase, next, [{:reply, from, :ok}]}
        end

      _ ->
        {:keep_state_and_data, [{:reply, from, {:error, :still_unknown}}]}
    end
  catch
    :exit, _ -> {:keep_state_and_data, [{:reply, from, {:error, :still_unknown}}]}
  end

  def handle_event({:call, from}, _, _, _),
    do: {:keep_state_and_data, [{:reply, from, {:error, :invalid_phase}}]}

  def handle_event(_, _, _, _), do: :keep_state_and_data

  defp finish(phase, d, result, kind, parent) do
    next = %{d | result: result}
    report(phase, next, kind, %{message_id: d.message_id}, parent)
    Pool.release(d.grant.attempt_id, self())

    if controller = Process.whereis(Tax.Lab.Controller),
      do: send(controller, {:lab_terminal, d.run_id, d.grant.scope, d.grant.attempt_id, phase})

    {:next_state, phase, next}
  end
end
