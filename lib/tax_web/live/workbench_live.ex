defmodule TaxWeb.WorkbenchLive do
  @moduledoc "Per-connection UI shell. It owns a cursor, not the canonical model or shared runtime."
  use Phoenix.LiveView, layout: false
  alias Tax.Core.{Explorer, Projection, Session}
  alias Tax.Knowledge.{Catalog, Discovery}
  alias Tax.Runtime.{Experiments, Journal, Observe, Run}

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
        check: nil,
        observation: empty_observation(),
        live_id: Observe.run_id()
      )

    if connected?(socket), do: Process.send_after(self(), :poll, 1_000)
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
      nil -> {:noreply, socket}
      card -> {:noreply, push_patch(socket, to: "/mechanisms/" <> card["id"])}
    end
  end

  def handle_event("tax", %{"action" => "scenario", "id" => id}, socket) do
    card = socket.assigns.session.card

    case Enum.find(card["scenarios"], &(&1["id"] == id)) do
      nil ->
        {:noreply, socket}

      scenario ->
        {:noreply, socket |> choose_session(Session.select(card, scenario)) |> publish()}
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
    case Session.configure(socket.assigns.session, inputs) do
      {:ok, session} -> {:noreply, socket |> choose_session(session) |> publish()}
      {:error, reason} -> {:noreply, assign(socket, status: reason) |> publish()}
    end
  end

  def handle_event("tax", %{"action" => "review"} = params, socket) do
    case Discovery.review(socket.assigns.reviews, params) do
      {:ok, reviews} -> {:noreply, assign(socket, reviews: reviews) |> publish()}
      {:error, reason} -> {:noreply, assign(socket, status: reason) |> publish()}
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
    case socket.assigns.session.card["id"] do
      "liveview" ->
        {:message_queue_len, len} = Process.info(self(), :message_queue_len)

        Observe.emit(
          "liveview",
          socket.assigns.live_id,
          "reduce",
          "LiveView handled a sample command",
          %{mailbox_len: len}
        )

      "journal" ->
        sample = safe_read("journal")

        unless sample[:unavailable] do
          Observe.emit(
            "journal",
            socket.assigns.live_id,
            "read",
            "Journal metadata sampled before this append",
            Map.take(sample, [:head, :retained, :evicted])
          )
        end

      _ ->
        :ok
    end

    {:noreply, assign(socket, mode: "observe") |> refresh() |> publish()}
  end

  def handle_event("tax", %{"action" => "refresh"}, socket),
    do: {:noreply, socket |> refresh() |> publish()}

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def handle_info(:poll, socket) do
    Process.send_after(self(), :poll, 1_000)
    next = refresh(socket)

    if next.assigns.observation != socket.assigns.observation or
         next.assigns.manifest != socket.assigns.manifest do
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
      assign(socket, mode: mode, run: run, manifest: manifest, observation: empty_observation())

    try do
      task = Task.Supervisor.async_nolink(Tax.TaskSupervisor, fn -> fun.(run) end)
      deadline = Process.send_after(self(), {:run_timeout, task.ref}, 10_000)
      assign(socket, task: task, deadline: deadline, status: "Experiment running") |> publish()
    rescue
      _ in RuntimeError ->
        finish_work(socket, "failed", "Experiment capacity unavailable", []) |> publish()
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

  defp choose(socket, card), do: choose_session(socket, Session.new(card))

  defp choose_session(socket, session) do
    socket
    |> cancel_work()
    |> assign(
      session: session,
      mode: "model",
      run: nil,
      manifest: nil,
      status: "Ready",
      check: nil,
      observation: empty_observation()
    )
  end

  defp refresh(%{assigns: %{mode: "model", manifest: nil}} = socket), do: socket

  defp refresh(%{assigns: %{mode: "model"}} = socket),
    do: update(socket, :manifest, &Run.note_epoch(&1, Run.epoch()))

  defp refresh(socket) do
    a = socket.assigns

    observation =
      if a.mode == "run" and is_nil(a.run) do
        empty_observation()
      else
        safe_read(a.session.card["id"], if(a.mode == "run", do: a.run, else: nil))
      end

    assign(socket,
      observation: observation,
      manifest: Run.note_epoch(a.manifest, observation.epoch)
    )
  end

  defp safe_read(id, run \\ nil) do
    Journal.read(id, run)
  catch
    :exit, _ -> Map.put(empty_observation(), :unavailable, true)
  end

  defp empty_observation, do: %{epoch: nil, head: 0, retained: 0, evicted: 0, events: []}

  defp publish(socket) do
    if connected?(socket), do: push_event(socket, "tax:state", view(socket.assigns)), else: socket
  end

  defp view(a),
    do:
      Projection.workbench(
        Catalog.summary(),
        a.session,
        Map.take(a, [:mode, :run, :task, :status, :observation, :check, :manifest, :reviews])
      )
end
