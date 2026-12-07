defmodule TaxWeb.AtlasLive do
  @moduledoc "Read-only atlas navigation and explicitly scoped laboratory commands."
  use Phoenix.LiveView, layout: false
  alias Tax.Atlas.{Capture, Descriptor, Evidence, Sampler, Self, Transport}
  alias Tax.Knowledge.{Catalog, Discovery}
  alias Tax.Lab.Controller
  alias Tax.Runtime.Observe

  @lenses ~w(architecture supervision communication resources authority source failure)
  @modes ~w(live replay fixture)

  @impl true
  def mount(_params, _session, socket) do
    session_id = Observe.run_id()

    if connected?(socket) do
      Registry.register(Tax.Registry, {:atlas_session, session_id}, %{route: "app", mode: "live"})
    end

    {:ok,
     assign(socket,
       session_id: session_id,
       context: %{mode: "live", route: "app", lens: "architecture"},
       latest: latest(),
       initial_payload: nil,
       delivery_credit: nil,
       reviews: %{},
       view_seq: 0
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    mode = params["mode"] || "live"
    lens = params["lens"] || "architecture"
    route = route(socket.assigns.live_action, params)

    ctx = %{
      mode: if(mode in @modes, do: mode, else: "invalid"),
      route: route,
      lens: if(lens in @lenses, do: lens, else: "architecture"),
      run: bounded(params["run"]),
      epoch: bounded(params["epoch"]),
      pos: position(params["pos"]),
      fixture: bounded(params["fixture"]),
      fixture_pos: position(params["fixture_pos"]),
      focus: bounded(params["focus"], 512),
      inc: bounded(params["inc"])
    }

    if connected?(socket) do
      Registry.update_value(Tax.Registry, {:atlas_session, socket.assigns.session_id}, fn _ ->
        %{
          route: if(String.starts_with?(route, "source:"), do: "source", else: route),
          mode: ctx.mode
        }
      end)
    end

    socket =
      assign(socket,
        context: ctx,
        latest: latest(),
        delivery_credit: nil,
        view_seq: socket.assigns.view_seq + 1
      )

    socket =
      if is_nil(socket.assigns.initial_payload),
        do: assign(socket, initial_payload: Jason.encode!(payload(socket.assigns, true))),
        else: socket

    {:noreply, publish(socket)}
  end

  defp route(:overview, _), do: "app"

  defp route(:sources, %{"id" => id}),
    do: if(Descriptor.source(id), do: "source:" <> id, else: "not-found")

  defp route(:sources, _), do: "sources"

  defp route(:source, %{"source_id" => id}),
    do: if(Descriptor.source(id), do: "source:" <> id, else: "not-found")

  defp route(:templates, _), do: "templates"
  defp route(:coverage, _), do: "coverage"

  defp route(:circuit, %{"subsystem" => id}),
    do: if(match?(%{"parent_id" => "app"}, Descriptor.node(id)), do: id, else: "not-found")

  defp route(:interior, %{"subsystem" => sub, "node" => id}) do
    case Descriptor.node(id) do
      %{"subsystem_id" => ^sub, "parent_id" => ^sub} -> id
      _ -> "not-found"
    end
  end

  defp route(_, _), do: "not-found"

  defp command_target(%{"target" => %{"logical_id" => id}}) when is_binary(id), do: id
  defp command_target(_), do: nil

  defp bounded(value, max \\ 128)
  defp bounded(value, max) when is_binary(value) and byte_size(value) <= max, do: value
  defp bounded(_, _), do: nil

  defp position(value) when is_binary(value) and byte_size(value) <= 4 do
    case Integer.parse(value) do
      {n, ""} when n in 0..512 -> n
      _ -> nil
    end
  end

  defp position(_), do: nil

  @impl true
  def render(assigns) do
    ~H"""
    <div id="tax-atlas" phx-hook="TaxAtlas" phx-update="ignore" data-state={@initial_payload}>
      <h1>Tax / Living codebase atlas</h1>
      <p>Connecting to the local application. Runtime values require a live connection.</p>
      <a href="/mechanisms/admission">Open original workbench</a>
    </div>
    """
  end

  @impl true
  def handle_info({:atlas_sample, ticket}, %{assigns: %{delivery_credit: ticket}} = socket)
      when is_reference(ticket) do
    {:noreply, socket |> assign(latest: latest(), delivery_credit: nil) |> publish()}
  end

  def handle_info(_, socket), do: {:noreply, socket}

  @impl true
  def handle_event("atlas", %{"action" => "watch"}, socket) do
    ticket = make_ref()

    if connected?(socket) and Self.safe(fn -> Sampler.arm(ticket) end) == :ok do
      {:reply, %{ok: true}, assign(socket, delivery_credit: ticket)}
    else
      {:reply, %{ok: false}, socket}
    end
  end

  def handle_event("atlas", %{"action" => "refresh"}, socket) do
    socket = assign(socket, latest: latest(), delivery_credit: nil)
    {:reply, payload(socket.assigns, true), socket}
  end

  def handle_event("atlas", %{"action" => "review_candidate", "review" => review}, socket)
      when is_map(review) do
    candidate =
      Enum.find(Descriptor.document()["discovery_candidates"], &(&1["id"] == review["id"]))

    if connected?(socket) and socket.assigns.context.mode == "live" and
         socket.assigns.context.route == "knowledge.discovery" and
         is_map(candidate) and candidate["source_status"] == "matching bytes" and
         Map.get(socket.assigns.latest.source.files, candidate["path"]) == "committed" do
      case Discovery.review(socket.assigns.reviews, review) do
        {:ok, reviews} ->
          {:reply, %{ok: true, reviews: reviews}, assign(socket, reviews: reviews)}

        {:error, reason} ->
          {:reply, %{ok: false, message: reason}, socket}
      end
    else
      {:reply, %{ok: false, message: "Live discovery with matching committed source required"},
       socket}
    end
  end

  def handle_event("atlas", %{"action" => "atlas_command", "request" => request}, socket)
      when is_map(request) do
    if connected?(socket) and socket.assigns.context.mode == "live" and
         socket.assigns.context.route == command_target(request) and
         is_nil(socket.assigns.context.inc) do
      {result, command_context} =
        try do
          Controller.command_with_context(request)
        catch
          :exit, _ -> {{:error, :lab_unavailable_or_outcome_unknown}, nil}
        end

      response =
        case result do
          :ok -> %{ok: true, message: "Operation acknowledged; inspect live owner evidence."}
          {:error, reason} -> %{ok: false, message: to_string(reason)}
        end

      response = Map.put(response, :command_context, command_context)

      {:reply, response, socket}
    else
      {:reply, %{ok: false, message: "Live lab context required"}, socket}
    end
  end

  def handle_event(
        "atlas",
        %{"action" => "export_capture", "run" => run, "epoch" => epoch},
        socket
      ) do
    capture = Self.safe(fn -> Capture.read() end)
    active_run = Self.safe(fn -> Controller.snapshot().run_id end)

    if connected?(socket) and socket.assigns.context.mode in ["live", "replay"] and
         active_run == run and is_map(capture) and capture.run_id == run and
         capture.epoch == epoch and is_binary(run) do
      export = %{
        schema_version: "1.0.0",
        descriptor_revision: Descriptor.revision(),
        catalog_revision: Catalog.revision(),
        vm_id: Observe.vm_id(),
        consistent_cut: false,
        capture: capture
      }

      {:reply, Transport.export(export), socket}
    else
      {:reply, %{ok: false, message: "Capture unavailable or context changed"}, socket}
    end
  end

  def handle_event(
        "atlas",
        %{
          "action" => "event_page",
          "run" => run,
          "epoch" => epoch,
          "position" => pos,
          "ending" => ending
        },
        socket
      ) do
    ctx = socket.assigns.context
    capture = Self.safe(fn -> Capture.read() end)
    active_run = Self.safe(fn -> Controller.snapshot().run_id end)

    allowed =
      ctx.mode == "live" or
        (ctx.mode == "replay" and ctx.run == run and ctx.epoch == epoch and ctx.pos == pos)

    with true <- connected?(socket) and allowed and active_run == run and is_binary(run),
         %{run_id: ^run, epoch: ^epoch} <- capture,
         page when is_map(page) <- Capture.page(capture, pos, ending) do
      {:reply, %{ok: true, run: run, epoch: epoch, page: page}, socket}
    else
      _ -> {:reply, %{ok: false, message: "Page unavailable or context changed"}, socket}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp latest,
    do:
      Self.safe(fn -> Sampler.latest() end) ||
        %{frame: nil, source: %{repository: nil, revision: nil, files: %{}}}

  defp publish(socket) do
    if connected?(socket),
      do: push_event(socket, "atlas:state", payload(socket.assigns, false)),
      else: socket
  end

  defp payload(a, descriptor?) do
    ctx = a.context
    live = a.latest.frame

    frame =
      case ctx.mode do
        "live" ->
          live

        "replay" ->
          ctx |> replay(live) |> Transport.frame()

        _ ->
          %{
            mode: ctx.mode,
            provenance: "declared",
            instances: %{},
            events: [],
            metrics: [],
            quality: %{status: "No live data in this mode"}
          }
      end

    data = %{
      context: ctx,
      frame: frame,
      source: a.latest.source,
      view_seq: a.view_seq,
      reviews: a.reviews
    }

    if descriptor?, do: Map.put(data, :descriptor, Descriptor.document()), else: data
  end

  defp replay(ctx, live) do
    capture = Self.safe(fn -> Capture.read() end)
    active_run = Self.safe(fn -> Controller.snapshot().run_id end)
    capture = if is_binary(active_run) and active_run == ctx.run, do: capture, else: nil

    case Capture.frame_at(capture, ctx.run, ctx.epoch, ctx.pos) do
      {:ok, historical} ->
        instances =
          Map.new(historical.states, &replay_instance(&1, historical.independent_samples))

        page = Capture.page(capture, ctx.pos, ctx.pos)
        evidence = Evidence.project(capture, %{}, ctx.pos)
        quality = Capture.prefix_quality(capture, historical.events, ctx.pos)

        %{
          schema_version: "1.0.0",
          frame_id: "#{ctx.epoch}:replay:#{ctx.pos}",
          frame_seq: live && live.frame_seq,
          mode: "replay",
          provenance: "observed",
          consistent_cut: false,
          context: %{
            project_id: "tax",
            vm_id: Observe.vm_id(),
            catalog_revision: Catalog.revision(),
            descriptor_revision: Descriptor.revision(),
            run_id: ctx.run,
            journal_epoch: ctx.epoch,
            stream_id: live && live.context.stream_id
          },
          instances: instances,
          metrics: Capture.metric_history(capture, ctx.pos),
          prior_owner_reports: prior_reports(capture, ctx),
          events: page.events,
          event_page: Map.delete(page, :events),
          laws: evidence.laws,
          owner_reports: evidence.owner_reports,
          evidence: evidence.evidence,
          command_readbacks: evidence.command_readbacks,
          lifecycle: historical.lifecycle,
          incarnation_positions: historical.incarnation_positions,
          independent_samples: historical.independent_samples,
          edge_activity: evidence.edge_activity,
          capture: %{
            head: historical.head,
            run_id: ctx.run,
            epoch: ctx.epoch,
            discontinuity: capture.discontinuity,
            status: capture.status,
            gap_count: quality.gap_count,
            missing_parent_count: quality.missing_parent_count,
            collector_loss: quality.collector_loss,
            first_loss_after_pos: quality.first_loss_after_pos,
            losses: quality.losses
          },
          cursor: %{
            pos: ctx.pos,
            head_pos: historical.head,
            event_id: if(ctx.pos > 0, do: List.last(historical.events).event_id),
            follow: false
          },
          quality: %{
            status:
              "Retained prefix; independent point samples only where captured at this position"
          },
          live_head: live && get_in(live, [:capture, :head])
        }

      _ ->
        %{
          mode: "replay",
          provenance: "declared",
          instances: %{},
          metrics: [],
          events: [],
          quality: %{status: "Historical position unavailable; return to live explicitly"}
        }
    end
  end

  defp replay_instance({id, sample}, independent_samples) do
    independent = independent_samples[id]
    matched = independent && independent.incarnation_id == sample.incarnation_id

    {id,
     %{
       physical_id: id,
       physical_instance_id: id,
       incarnation_id: sample.incarnation_id,
       runtime_status: Map.get(sample, :runtime_status, "unknown"),
       state_origin:
         if(Map.has_key?(sample, :event_id), do: "retained_owner_record", else: "reset_baseline"),
       state: sample.state,
       event_refs: Enum.filter([Map.get(sample, :event_id)], &is_binary/1),
       quality: %{status: if(is_map(sample.state), do: "historical", else: "unavailable")},
       sample_at_ms: if(matched, do: independent.sample_at_ms),
       metrics: if(matched, do: independent.metrics, else: %{})
     }}
  end

  defp prior_reports(capture, ctx) do
    case Capture.frame_at(capture, ctx.run, ctx.epoch, ctx.pos - 1) do
      {:ok, prefix} -> prefix.states
      _ -> %{}
    end
  end
end
