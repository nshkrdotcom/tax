defmodule TaxWeb.WorkbenchLive do
  @moduledoc "Per-connection UI shell. It owns a cursor, not the canonical model or shared runtime."
  use Phoenix.LiveView, layout: false
  alias Tax.Core.{Explorer, Projection, Session}
  alias Tax.Knowledge.{Catalog, Discovery}
  alias Tax.Runtime.{Experiments, Journal, Observe, Run, RunWorker}

  @impl true
  def mount(_params, _session, socket) do
    card = Catalog.get("admission")

    socket =
      assign(socket,
        session: Session.new(card),
        mode: "model",
        run: nil,
        task: nil,
        deadline: nil,
        manifest: nil,
        reviews: %{},
        status: "Ready",
        input_validation: nil,
        check: nil,
        observation: empty_observation(),
        run_observation: empty_observation(),
        live_id: Observe.run_id()
      )

    if connected?(socket) do
      Registry.register(Tax.Registry, {:workbench_session, socket.assigns.live_id}, %{
        mechanism: card["id"],
        mode: "model"
      })

      Process.send_after(self(), :poll, 1_000)
    end

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    card = Catalog.get(params["id"]) || Catalog.get("admission")
    {:noreply, choose(socket, card) |> publish()}
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :payload, Jason.encode!(view(assigns)))

    ~H"""
    <div id="tax-workbench" phx-hook="TaxWorkbench" phx-update="ignore" data-state={@payload}>
      <div class="loading">
        <h1>Tax / Machinery workbench</h1><p>Connecting to the local BEAM…</p>
      </div>
    </div>
    """
  end

  @impl true
  # tax:source liveview
  def handle_event("tax", %{"action" => "select", "id" => id}, socket) do
    case Catalog.get(id) do
      nil ->
        {:noreply, socket}

      card ->
        if card["id"] == socket.assigns.session.card["id"] do
          {:noreply, socket}
        else
          {:noreply, push_patch(socket, to: "/mechanisms/" <> card["id"])}
        end
    end
  end

  def handle_event("tax", %{"action" => "scenario", "id" => id}, socket) do
    card = socket.assigns.session.card

    case Enum.find(card["scenarios"], &(&1["id"] == id)) do
      nil ->
        {:noreply, socket}

      scenario ->
        if id == socket.assigns.session.scenario and is_nil(socket.assigns.session.inputs) do
          {:noreply, socket}
        else
          {:noreply, socket |> choose_session(Session.select(card, scenario)) |> publish()}
        end
    end
  end

  def handle_event("tax", %{"action" => "seek", "index" => i}, socket) when is_integer(i) do
    {:noreply, update(socket, :session, &Session.seek(&1, i)) |> publish()}
  end

  def handle_event("tax", %{"action" => "mode", "mode" => mode}, socket)
      when mode in ["model", "run", "observe"] do
    socket = assign(socket, mode: mode) |> refresh()
    {:noreply, publish(socket)}
  end

  def handle_event("tax", %{"action" => "pulse"}, %{assigns: %{task: nil}} = socket) do
    id = socket.assigns.session.card["id"]

    if id in ["admission", "genserver"] do
      {:noreply,
       start_work(socket, "observe", fn run ->
         Run.capture(fn -> {Experiments.pulse(run), []} end)
       end)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("tax", %{"action" => "run"}, %{assigns: %{task: nil}} = socket) do
    s = socket.assigns.session
    id = s.card["id"]

    if Experiments.runnable?(id) do
      {:noreply, start_work(socket, "run", fn run -> Run.execute(s, run) end)}
    else
      {:noreply, assign(socket, status: "No execution adapter") |> publish()}
    end
  end

  def handle_event("tax", %{"action" => "configure", "inputs" => inputs}, socket) do
    attempt = System.unique_integer([:positive, :monotonic])

    case Session.configure(socket.assigns.session, inputs) do
      {:ok, session} ->
        {:noreply,
         socket
         |> choose_session(session)
         |> assign(input_validation: %{status: "accepted", attempt: attempt})
         |> publish()}

      {:error, reason} ->
        {:noreply,
         assign(socket,
           status: reason,
           input_validation: %{status: "rejected", message: reason, attempt: attempt}
         )
         |> publish()}
    end
  end

  def handle_event("tax", %{"action" => "review"} = params, socket) do
    case Discovery.review(socket.assigns.reviews, params) do
      {:ok, reviews} ->
        {:noreply,
         assign(socket, reviews: reviews, status: "Review saved for this session") |> publish()}

      {:error, reason} ->
        {:noreply, assign(socket, status: reason) |> publish()}
    end
  end

  def handle_event("tax", %{"action" => "cancel"}, socket),
    do: {:noreply, socket |> cancel_work() |> refresh() |> publish()}

  def handle_event(
        "tax",
        %{"action" => "check"},
        %{assigns: %{mode: "model", check: nil, session: %{inputs: nil}}} = socket
      ) do
    result = Explorer.check(socket.assigns.session.card, 4, 512)
    {:noreply, assign(socket, check: result) |> publish()}
  end

  def handle_event("tax", %{"action" => "sample"}, socket) do
    status =
      case sample(socket.assigns.session.card["id"], socket.assigns.live_id) do
        %{} -> "Actual app sample retained"
        {:error, :observation_unavailable} -> "Sample unavailable; no observation retained"
        _ -> "No self-sample adapter"
      end

    {:noreply, assign(socket, mode: "observe", status: status) |> refresh() |> publish()}
  end

  def handle_event("tax", %{"action" => "refresh"}, socket) do
    socket = refresh(socket)
    {:reply, view(socket.assigns), socket}
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def handle_info(:poll, socket) do
    Process.send_after(self(), :poll, 1_000)
    next = refresh(socket)

    if next.assigns.observation != socket.assigns.observation or
         next.assigns.manifest != socket.assigns.manifest or
         next.assigns.run_observation != socket.assigns.run_observation do
      {:noreply, publish(next)}
    else
      {:noreply, next}
    end
  end

  def handle_info(
        {ref, {result, comparison, capture}},
        %{assigns: %{task: %Task{ref: ref}}} = socket
      ) do
    Process.demonitor(ref, [:flush])

    {status, message} =
      case result do
        {:ok, text} -> {"completed", text}
        {:error, text} -> {"failed", "Experiment failed: #{text}"}
      end

    {:noreply,
     socket |> finish_work(status, message, comparison, capture) |> refresh() |> publish()}
  end

  def handle_info({:DOWN, ref, :process, _, _}, %{assigns: %{task: %Task{ref: ref}}} = socket) do
    {:noreply,
     socket
     |> finish_work("failed", "Experiment ended without result", [])
     |> refresh()
     |> publish()}
  end

  def handle_info({:run_timeout, ref}, %{assigns: %{task: %Task{ref: ref}}} = socket) do
    Task.shutdown(socket.assigns.task, :brutal_kill)

    {:noreply,
     socket |> finish_work("failed", "Experiment deadline exceeded", []) |> refresh() |> publish()}
  end

  def handle_info(_, socket), do: {:noreply, socket}

  @impl true
  def terminate(_reason, socket) do
    if socket.assigns[:task], do: Task.shutdown(socket.assigns.task, :brutal_kill)
    :ok
  end

  defp start_work(socket, mode, fun) do
    run = Observe.run_id()

    manifest =
      Run.manifest(
        socket.assigns.session,
        run,
        Run.epoch(),
        if(mode == "run", do: "command", else: "pulse")
      )

    socket =
      assign(socket,
        mode: mode,
        run: run,
        manifest: manifest,
        observation: empty_observation(),
        run_observation: empty_observation()
      )

    registration = %{
      mechanism: socket.assigns.session.card["id"],
      owner_session: socket.assigns.live_id,
      mode: mode
    }

    try do
      task =
        RunWorker.start(self(), fn ->
          Registry.register(Tax.Registry, {:workbench_run, run}, registration)
          fun.(run)
        end)

      deadline = Process.send_after(self(), {:run_timeout, task.ref}, 10_000)
      assign(socket, task: task, deadline: deadline, status: "Experiment running") |> publish()
    rescue
      error in RuntimeError ->
        message =
          if RunWorker.capacity_error?(error),
            do: "Experiment capacity unavailable",
            else: "Experiment worker could not start"

        finish_work(socket, "failed", message, []) |> publish()
    catch
      :exit, _ ->
        finish_work(socket, "failed", "Experiment supervisor unavailable", []) |> publish()
    end
  end

  defp finish_work(socket, status, message, comparison, capture \\ nil) do
    if socket.assigns.deadline, do: Process.cancel_timer(socket.assigns.deadline)

    manifest =
      Run.finish(socket.assigns.manifest, status, message, Run.epoch(), comparison, capture)

    assign(socket, task: nil, deadline: nil, manifest: manifest, status: message)
  end

  defp cancel_work(%{assigns: %{task: nil}} = socket), do: socket

  defp cancel_work(socket) do
    Task.shutdown(socket.assigns.task, :brutal_kill)
    finish_work(socket, "cancelled", "Cancelled locally; external effects not inferred", [])
  end

  defp choose(socket, card) do
    if socket.assigns.session.card["id"] == card["id"],
      do: socket,
      else: choose_session(socket, Session.new(card))
  end

  defp choose_session(socket, session) do
    socket
    |> cancel_work()
    |> assign(
      session: session,
      mode: "model",
      run: nil,
      manifest: nil,
      status: "Ready",
      input_validation: nil,
      check: nil,
      observation: empty_observation(),
      run_observation: empty_observation()
    )
  end

  defp refresh(socket) do
    a = socket.assigns
    id = a.session.card["id"]
    run_observation = if a.run, do: safe_read(id, a.run), else: empty_observation()

    observation =
      case a.mode do
        "model" -> empty_observation()
        "run" -> run_observation
        "observe" -> safe_read(id)
      end

    assign(socket,
      observation: observation,
      run_observation: run_observation,
      manifest: Run.note_observation(a.manifest, run_observation, a.run_observation)
    )
  end

  defp sample("liveview", run) do
    {:message_queue_len, len} = Process.info(self(), :message_queue_len)

    Observe.emit("liveview", run, "reduce", "LiveView handled a sample command", %{
      mailbox_len: len
    })
  end

  defp sample("journal", run) do
    sample = safe_read("journal")

    if sample[:unavailable] do
      {:error, :observation_unavailable}
    else
      Observe.emit(
        "journal",
        run,
        "read",
        "Journal metadata sampled before this append",
        Map.take(sample, [:head, :retained, :evicted])
      )
    end
  end

  defp sample(_, _), do: :unsupported

  defp safe_read(id, run \\ nil) do
    Journal.read(id, run)
  catch
    :exit, _ -> Map.put(empty_observation(), :unavailable, true)
  end

  defp empty_observation, do: %{epoch: nil, head: 0, retained: 0, evicted: 0, events: []}

  defp publish(socket) do
    if connected?(socket) do
      Registry.update_value(Tax.Registry, {:workbench_session, socket.assigns.live_id}, fn _ ->
        %{
          mechanism: socket.assigns.session.card["id"],
          mode: socket.assigns.mode,
          run_id: socket.assigns.run
        }
      end)

      push_event(socket, "tax:state", view(socket.assigns))
    else
      socket
    end
  end

  defp view(a),
    do:
      Projection.workbench(
        Catalog.summary(),
        a.session,
        Map.take(a, [
          :mode,
          :run,
          :task,
          :status,
          :input_validation,
          :observation,
          :run_observation,
          :live_id,
          :check,
          :manifest,
          :reviews
        ])
      )
end
