defmodule Tax.Atlas.Sampler do
  @moduledoc "One sampler for every atlas connection; bounded point samples and coalesced fanout."
  use GenServer
  alias Tax.Atlas.{Capture, Descriptor, Evidence, Self, SourceLinks}
  alias Tax.Lab.Controller
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.{Journal, Observe}
  @topic "tax:atlas"
  @interval 1_000

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def latest, do: GenServer.call(__MODULE__, :latest, 4_000)
  def subscribe, do: Phoenix.PubSub.subscribe(Tax.PubSub, @topic)
  @impl true
  def init(_) do
    stream = Observe.run_id()

    {:ok, %{stream: stream, seq: 0, frame: nil, history: %{}, source: SourceLinks.metadata()},
     {:continue, :sample}}
  end

  @impl true
  def handle_continue(:sample, s), do: {:noreply, collect(s)}
  @impl true
  def handle_call(:latest, _, s), do: {:reply, %{frame: s.frame, source: s.source}, s}
  @impl true
  def handle_info(:sample, s), do: {:noreply, collect(s)}
  def handle_info(_, s), do: {:noreply, s}

  defp collect(s) do
    now = System.system_time(:millisecond)
    instances = Self.sample()
    run = get_in(instances, ["lab.controller", :state, :run_id])
    instances = scope_samples(instances, run)
    capture = capture_for(run)
    journal = Self.safe(fn -> Journal.atlas_snapshot() end)

    history = update_history(instances, s.history, now)
    metrics = metric_samples(history)
    page = if capture, do: Capture.page(capture, capture.head, capture.head)
    evidence = Evidence.project(capture, instances)
    seq = s.seq + 1

    frame = %{
      schema_version: "1.0.0",
      frame_id: s.stream <> ":" <> Integer.to_string(seq),
      frame_seq: seq,
      mode: "live",
      provenance: "observed",
      consistent_cut: false,
      assembled_at_ms: now,
      context: %{
        project_id: "tax",
        descriptor_revision: Descriptor.revision(),
        catalog_revision: Catalog.revision(),
        vm_id: Observe.vm_id(),
        stream_id: s.stream,
        run_id: run,
        journal_epoch: capture && capture.epoch
      },
      instances: instances,
      metrics: metrics,
      aggregates: %{
        mapped: physical_totals(instances),
        vm: %{
          process_count: :erlang.system_info(:process_count),
          memory_bytes: :erlang.memory(:total),
          schedulers_online: :erlang.system_info(:schedulers_online)
        }
      },
      events: if(page, do: page.events, else: []),
      event_page: page && Map.delete(page, :events),
      laws: evidence.laws,
      owner_reports: evidence.owner_reports,
      edge_activity: evidence.edge_activity,
      legacy_events: if(journal, do: journal.events, else: []),
      capture: capture && Map.drop(capture, [:records, :baseline]),
      journal: journal && Map.delete(journal, :events),
      quality: %{
        status: "point samples, not an atomic cut",
        capture_status: capture && capture.status
      }
    }

    Phoenix.PubSub.broadcast(Tax.PubSub, @topic, {:atlas_sample, s.stream, seq})
    Process.send_after(self(), :sample, @interval)
    %{s | seq: seq, frame: frame, history: history}
  end

  defp capture_for(run) when is_binary(run) do
    case Self.safe(fn -> Capture.read() end) do
      %{run_id: ^run} = capture ->
        capture

      %{run_id: nil} ->
        Self.safe(fn -> Controller.recover_capture() end)

        case Self.safe(fn -> Capture.read() end) do
          %{run_id: ^run} = capture -> capture
          _ -> nil
        end

      _ ->
        nil
    end
  end

  defp capture_for(_), do: nil

  defp scope_samples(instances, run) do
    Map.new(instances, fn {id, sample} ->
      if String.starts_with?(id, "lab.") and is_map(sample.state) and
           Map.has_key?(sample.state, :run_id) and sample.state.run_id != run do
        {id,
         %{
           sample
           | state: nil,
             quality: %{status: "unavailable", reason: "Run changed during probe"}
         }}
      else
        {id, sample}
      end
    end)
  end

  defp physical_totals(instances) do
    owners =
      instances
      |> Map.values()
      |> Enum.filter(&is_binary(&1.incarnation_id))
      |> Enum.uniq_by(&{&1.physical_instance_id, &1.incarnation_id})

    %{
      mapped_processes: Enum.count(owners, &(&1.runtime_status in ["running", "suspended"])),
      unavailable_roles:
        Enum.count(instances, fn {_, i} -> i.runtime_status == "unknown" and is_nil(i.state) end),
      memory_bytes: Enum.sum(Enum.map(owners, &Map.get(&1.metrics, :memory, 0)))
    }
  end

  defp update_history(instances, old_history, now) do
    Enum.reduce(instances, %{}, fn {id, i}, acc ->
      rows =
        Enum.map(i.metrics, fn {metric, value} ->
          key = {id, metric, i.incarnation_id}

          samples =
            Enum.take(
              Map.get(old_history, key, []) ++
                [%{timestamp_ms: now, value: value, quality: "observed"}],
              -60
            )

          {key, samples}
        end)

      Map.merge(acc, Map.new(rows))
    end)
  end

  defp metric_samples(history) do
    Enum.map(history, fn {{id, metric, inc}, values} ->
      %{
        physical_instance_id: id,
        incarnation_id: inc,
        metric_id: metric,
        unit: if(metric == :memory, do: "bytes", else: to_string(metric)),
        samples: values
      }
    end)
  end
end
