defmodule Tax.Atlas.Sampler do
  @moduledoc "One sampler for every atlas connection; bounded point samples and coalesced fanout."
  use GenServer
  alias Tax.Atlas.{Capture, Descriptor, Evidence, Self, SourceLinks, Transport}
  alias Tax.Knowledge.Catalog
  alias Tax.Lab.Controller
  alias Tax.Runtime.{Journal, Observe}
  @max_waiters 128
  @interval 1_000

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def latest, do: GenServer.call(__MODULE__, :latest, 4_000)
  @doc "Grant one delivery credit from a connected atlas view."
  def arm(ticket) when is_reference(ticket), do: GenServer.call(__MODULE__, {:arm, ticket}, 250)
  @impl true
  def init(_) do
    stream = Observe.run_id()

    {:ok,
     %{
       stream: stream,
       seq: 0,
       frame: nil,
       history: %{},
       previous_instances: %{},
       retired_instances: [],
       source: SourceLinks.metadata(),
       waiters: %{}
     }, {:continue, :sample}}
  end

  @impl true
  def handle_continue(:sample, s), do: {:noreply, collect(s)}
  @impl true
  def handle_call(:latest, _, s), do: {:reply, %{frame: s.frame, source: s.source}, s}

  def handle_call({:arm, ticket}, {pid, _}, s) do
    if Map.has_key?(s.waiters, pid) or map_size(s.waiters) < @max_waiters do
      {:reply, :ok, %{s | waiters: Map.put(s.waiters, pid, ticket)}}
    else
      {:reply, {:error, :delivery_busy}, s}
    end
  end

  @impl true
  def handle_info(:sample, s), do: {:noreply, collect(s)}
  def handle_info(_, s), do: {:noreply, s}

  defp collect(s) do
    started = System.monotonic_time(:millisecond)
    before = Self.safe(fn -> Capture.head() end)
    instances = Self.sample()
    run = get_in(instances, ["lab.controller", :state, :run_id])
    instances = scope_samples(instances, run)
    capture = capture_for(run)
    journal = Self.safe(fn -> Journal.atlas_snapshot() end)
    now = System.system_time(:millisecond)
    instances = mark_stale(instances, now)
    retain_independent_samples(before, capture, instances)
    history = update_history(instances, s.history)
    metrics = metric_samples(history)
    retired = retired_instances(s, instances, now)
    page = if capture, do: Capture.page(capture, capture.head, capture.head)

    stable_prefix = stable_prefix?(before, capture)
    evidence = Evidence.project(capture, if(stable_prefix, do: instances, else: %{}))
    seq = s.seq + 1

    frame = %{
      schema_version: "1.0.0",
      frame_id: s.stream <> ":" <> Integer.to_string(seq),
      frame_seq: seq,
      mode: "live",
      provenance: "observed",
      consistent_cut: false,
      assembled_at_ms: now,
      cursor: live_cursor(capture),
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
      sample_scope: %{
        retained_prefix_matched: !!stable_prefix,
        observed_before: sample_reference(before),
        observed_after: sample_reference(capture)
      },
      retired_instances: retired,
      lifecycle: evidence.lifecycle,
      incarnation_positions: evidence.incarnation_positions,
      metrics: metrics,
      aggregates: %{
        mapped: physical_totals(instances),
        groups: group_totals(instances),
        vm: %{
          process_count: :erlang.system_info(:process_count),
          memory_bytes: :erlang.memory(:total),
          schedulers_online: :erlang.system_info(:schedulers_online)
        }
      },
      events: sample_events(page),
      event_page: sample_metadata(page),
      laws: evidence.laws,
      owner_reports: evidence.owner_reports,
      evidence: evidence.evidence,
      command_readbacks: evidence.command_readbacks,
      edge_activity: evidence.edge_activity,
      legacy_events: sample_events(journal),
      capture: capture_summary(capture),
      journal: sample_metadata(journal),
      quality: %{
        status: "point samples, not an atomic cut",
        capture_status: capture && capture.status,
        collection_duration_ms: System.monotonic_time(:millisecond) - started,
        oldest_sample_age_ms:
          Enum.max(Enum.map(instances, fn {_, i} -> max(0, now - i.sample_at_ms) end), fn -> 0 end),
        stale_count: Enum.count(instances, fn {_, i} -> now - i.sample_at_ms > 2_000 end)
      }
    }

    frame = Transport.frame(frame)

    # A slow or suspended browser gets no second unsolicited frame until it
    # explicitly grants another credit. No per-client sample queue is retained.
    Enum.each(s.waiters, fn {pid, ticket} -> send(pid, {:atlas_sample, ticket}) end)
    Process.send_after(self(), :sample, @interval)

    %{
      s
      | seq: seq,
        frame: frame,
        history: history,
        previous_instances: instances,
        retired_instances: retired,
        waiters: %{}
    }
  end

  defp stable_prefix?(%{run_id: run, epoch: epoch, head: head}, %{
         run_id: run,
         epoch: epoch,
         head: head
       }),
       do: true

  defp stable_prefix?(_, _), do: false

  defp sample_reference(nil), do: nil
  defp sample_reference(capture), do: Map.take(capture, [:run_id, :epoch, :head])

  defp sample_events(nil), do: []
  defp sample_events(%{events: events}), do: events

  defp sample_metadata(nil), do: nil
  defp sample_metadata(sample), do: Map.delete(sample, :events)

  defp live_cursor(nil), do: %{pos: nil, head_pos: nil, event_id: nil, follow: true}

  defp live_cursor(capture) do
    last = List.last(capture.records)
    %{pos: capture.head, head_pos: capture.head, event_id: last && last.event_id, follow: true}
  end

  defp capture_summary(nil), do: nil

  defp capture_summary(capture) do
    capture
    |> Map.drop([:records, :baseline, :independent_samples])
    |> Map.merge(Capture.prefix_quality(capture, capture.records, capture.head))
  end

  defp retain_independent_samples(
         %{run_id: run, epoch: epoch, head: pos, status: "recording"},
         %{run_id: run, epoch: epoch, head: pos, status: "recording"},
         instances
       ) do
    Self.safe(fn -> Capture.record_samples(run, epoch, pos, instances) end)
  end

  defp retain_independent_samples(_, _, _), do: nil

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
             metrics: %{},
             quality: %{status: "unavailable", reason: "Run changed during probe"}
         }}
      else
        {id, sample}
      end
    end)
  end

  defp mark_stale(instances, now) do
    Map.new(instances, fn {id, sample} ->
      if now - sample.sample_at_ms > 2_000 and sample.quality.status == "fresh" do
        {id,
         %{sample | quality: %{status: "stale", reason: "Point sample older than two seconds"}}}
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
      |> Enum.uniq_by(& &1.incarnation_id)

    %{
      mapped_processes: Enum.count(owners, &(&1.runtime_status in ["running", "suspended"])),
      unavailable_roles:
        Enum.count(instances, fn {_, i} -> i.runtime_status == "unknown" and is_nil(i.state) end),
      memory_bytes:
        case Enum.flat_map(owners, fn owner -> Map.values(Map.take(owner.metrics, [:memory])) end) do
          [] -> nil
          values -> Enum.sum(values)
        end,
      memory_sampled_count: Enum.count(owners, &Map.has_key?(&1.metrics, :memory))
    }
  end

  @doc "Curated physical roles are deduplicated within each declared subsystem."
  def group_totals(instances) do
    nodes = Descriptor.document()["nodes"]

    nodes
    |> Enum.filter(&(&1["parent_id"] == "app"))
    |> Map.new(fn group ->
      ids =
        nodes
        |> Enum.filter(&(&1["subsystem_id"] == group["id"]))
        |> Enum.map(& &1["physical_id"])
        |> Enum.reject(&is_nil/1)
        |> Enum.uniq()

      members =
        Map.filter(instances, fn {id, sample} ->
          id in ids or Enum.any?(Map.get(sample, :logical_parents, []), &(&1 in ids))
        end)

      {group["id"], physical_totals(members) |> Map.put(:declared_physical_roles, length(ids))}
    end)
  end

  # A missing point is not proof of termination. Keep a bounded previous-owner
  # index, scoped to this sampler stream; no stale state is promoted to live.
  defp retired_instances(s, instances, now) do
    current = instances |> Map.values() |> MapSet.new(& &1.incarnation_id)

    removed =
      s.previous_instances
      |> Enum.filter(fn {_, old} ->
        is_binary(old.incarnation_id) and not MapSet.member?(current, old.incarnation_id)
      end)
      |> Enum.map(fn {id, old} ->
        old
        |> Map.take([
          :physical_id,
          :physical_instance_id,
          :logical_parents,
          :incarnation_id,
          :sample_at_ms
        ])
        |> Map.merge(%{
          id: id,
          no_longer_sampled_at_ms: now,
          status: "not in current bounded sample",
          last_sample: if(not String.starts_with?(id, "lab."), do: bounded_prior_sample(old))
        })
      end)

    (removed ++ s.retired_instances)
    |> Enum.reject(&MapSet.member?(current, &1.incarnation_id))
    |> Enum.uniq_by(& &1.incarnation_id)
    |> Enum.take(64)
  end

  defp bounded_prior_sample(old) do
    sample = Map.take(old, [:state, :metrics, :quality, :runtime_status, :sample_at_ms])

    if byte_size(Jason.encode!(sample)) <= 2_048, do: sample
  end

  defp update_history(instances, old_history) do
    Enum.reduce(instances, %{}, fn {id, i}, acc ->
      rows =
        Enum.map(i.metrics, fn {metric, value} ->
          key = {id, metric, i.incarnation_id}

          samples = append_metric_sample(Map.get(old_history, key, []), id, i, value)

          {key, samples}
        end)

      Map.merge(acc, Map.new(rows))
    end)
  end

  defp append_metric_sample(history, id, instance, value) do
    point = %{
      timestamp_ms: instance.sample_at_ms,
      value: value,
      quality: instance.quality.status,
      sample_id: "sample:#{id}:#{instance.incarnation_id}:#{instance.sample_at_ms}"
    }

    Enum.take(history ++ [point], if(String.starts_with?(id, "dynamic:"), do: -12, else: -60))
  end

  defp metric_samples(history) do
    Enum.map(history, fn {{id, metric, inc}, values} ->
      %{
        physical_instance_id: id,
        incarnation_id: inc,
        metric_id: metric,
        unit: metric_unit(metric),
        kind: if(metric == :reductions, do: "counter", else: "gauge"),
        samples: values
      }
    end)
  end

  def metric_unit(:memory), do: "bytes"
  def metric_unit(:message_queue_len), do: "messages"
  def metric_unit(:reductions), do: "reductions"
end
