defmodule TaxWeb.WorkbenchLive do
  @moduledoc "Per-connection UI shell. It owns a cursor, not the canonical model or shared runtime."
  use Phoenix.LiveView, layout: false
  alias Tax.Core.{Explorer, Projection, Session}
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.{Experiments, Journal, Observe}

  @impl true
  def mount(_params, _session, socket) do
    card = Catalog.get("admission")

    socket =
      assign(socket,
        session: Session.new(card),
        mode: "model",
        run: nil,
        task: nil,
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
        {:noreply,
         assign(socket, session: Session.select(card, scenario), mode: "model") |> publish()}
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
      {:noreply, start_work(socket, "observe", fn _ -> Experiments.pulse() end)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("tax", %{"action" => "run"}, %{assigns: %{task: nil}} = socket) do
    s = socket.assigns.session
    id = s.card["id"]
    scenario = Enum.find(s.card["scenarios"], &(&1["id"] == s.scenario))

    if Experiments.runnable?(id) do
      {:noreply,
       start_work(socket, "run", fn run -> Experiments.execute(id, run, scenario["actions"]) end)}
    else
      {:noreply, assign(socket, status: "No execution adapter") |> publish()}
    end
  end

  def handle_event(
        "tax",
        %{"action" => "check"},
        %{assigns: %{mode: "model", check: nil}} = socket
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

    if socket.assigns.mode != "model" do
      next = refresh(socket)

      if next.assigns.observation != socket.assigns.observation,
        do: {:noreply, publish(next)},
        else: {:noreply, next}
    else
      {:noreply, socket}
    end
  end

  def handle_info(
        {:tax_done, token, result},
        %{assigns: %{task: %{token: token, monitor: mon, run: run}}} = socket
      ) do
    Process.demonitor(mon, [:flush])

    text =
      case result do
        {:ok, message} -> message
        {:error, message} -> "Experiment failed: #{message}"
      end

    {:noreply,
     assign(socket,
       task: nil,
       status: if(socket.assigns.run == run, do: text, else: socket.assigns.status)
     )
     |> refresh()
     |> publish()}
  end

  def handle_info(
        {:DOWN, mon, :process, _, _},
        %{assigns: %{task: %{monitor: mon, run: run}}} = socket
      ) do
    {:noreply,
     assign(socket,
       task: nil,
       status:
         if(socket.assigns.run == run,
           do: "Experiment ended without result",
           else: socket.assigns.status
         )
     )
     |> refresh()
     |> publish()}
  end

  def handle_info(_, socket), do: {:noreply, socket}

  defp start_work(socket, mode, fun) do
    parent = self()
    token = make_ref()
    run = Observe.run_id()

    case Task.Supervisor.start_child(Tax.TaskSupervisor, fn ->
           send(parent, {:tax_done, token, fun.(run)})
         end) do
      {:ok, pid} ->
        assign(socket,
          task: %{token: token, monitor: Process.monitor(pid), run: run},
          mode: mode,
          run: run,
          status: "Experiment running",
          observation: empty_observation()
        )
        |> publish()

      {:error, _} ->
        assign(socket, status: "Experiment capacity unavailable") |> publish()
    end
  end

  defp choose(socket, card),
    do:
      assign(socket,
        session: Session.new(card),
        mode: "model",
        run: nil,
        status: "Ready",
        check: nil,
        observation: empty_observation()
      )

  defp refresh(%{assigns: %{mode: "model"}} = socket), do: socket

  defp refresh(%{assigns: %{mode: "run", run: nil}} = socket),
    do: assign(socket, observation: empty_observation())

  defp refresh(socket) do
    a = socket.assigns
    run = if a.mode == "run", do: a.run, else: nil
    assign(socket, observation: Journal.read(a.session.card["id"], run))
  catch
    :exit, _ -> assign(socket, observation: Map.put(empty_observation(), :unavailable, true))
  end

  defp safe_read(id) do
    Journal.read(id)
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
        Map.take(a, [:mode, :run, :task, :status, :observation, :check])
      )
end
