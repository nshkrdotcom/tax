defmodule Tax.Lab.Scenarios do
  @moduledoc "Fixed barrier-driven local experiments. A barrier is an independent probe, not a delay."
  alias Tax.Atlas.Capture
  alias Tax.Lab.{Channel, Pool, Store, Worker}
  alias Tax.Runtime.Observe

  defp command(name, target, args \\ %{}),
    do: %{label: name <> " / " <> target, action: {:command, name, target, args}}

  defp barrier(name), do: %{label: Atom.to_string(name), action: {:barrier, name}}

  defp submit(job \\ "job"),
    do: command("submit_job", "lab.controller", %{"job_id" => job, "payload" => "X"})

  defp grant(worker, job \\ "job"),
    do: command("transfer_authority", "lab.authority", %{"job_id" => job, "worker_id" => worker})

  defp dispatch(worker, job \\ "job"),
    do: command("dispatch_granted", "lab.worker-" <> worker, %{"job_id" => job})

  defp hold(worker), do: command("hold_next_request", "lab.channel", %{"worker_id" => worker})
  defp release, do: %{label: "Release the actually held envelope", action: :release_held}
  defp clean, do: [submit(), grant("a"), dispatch("a"), barrier(:clean_done)]

  def steps("S01"), do: clean()

  def steps("S02"),
    do: [
      submit(),
      hold("a"),
      grant("a"),
      dispatch("a"),
      barrier(:held),
      command("pause_worker", "lab.worker-a"),
      grant("b"),
      release(),
      barrier(:stale_before_b),
      dispatch("b"),
      command("resume_worker", "lab.worker-a"),
      barrier(:stale_done)
    ]

  def steps("S03"),
    do: [
      submit(),
      command("drop_next_reply", "lab.channel", %{"worker_id" => "a"}),
      grant("a"),
      dispatch("a"),
      barrier(:lost_reply),
      grant("b"),
      dispatch("b"),
      barrier(:reused),
      command("reconcile", "lab.worker-a", %{"job_id" => "job"}),
      barrier(:both_done)
    ]

  def steps("S04") do
    clean() ++
      Enum.flat_map([:payload, :epoch, :attempt, :owner, :scope, :run], fn variant ->
        [
          %{
            label: "Submit fixed invalid request: " <> Atom.to_string(variant),
            action: {:conflict, variant}
          },
          barrier(:conflict_rejected)
        ]
      end)
  end

  def steps("S05"),
    do: [
      submit(),
      hold("a"),
      grant("a"),
      dispatch("a"),
      barrier(:held),
      command("pause_worker", "lab.worker-a"),
      release(),
      barrier(:paused_mailbox),
      command("resume_worker", "lab.worker-a"),
      barrier(:clean_done),
      submit("second"),
      hold("a"),
      grant("a", "second"),
      dispatch("a", "second"),
      barrier(:held),
      %{label: "Crash the current worker and record its incarnation", action: :crash_worker},
      barrier(:replacement)
    ]

  def steps("S06"),
    do: [
      command("set_capacity", "lab.pool", %{"value" => 1}),
      submit(),
      submit("second"),
      command("surge_load", "lab.controller", %{"count" => 6}),
      %{
        label: "Bounded queue rejects ninth job",
        action:
          {:reject, "submit_job", "lab.controller", %{"job_id" => "overflow", "payload" => "X"}}
      },
      hold("a"),
      grant("a"),
      dispatch("a"),
      barrier(:held),
      %{
        label: "Second permit rejected at capacity one",
        action:
          {:reject, "transfer_authority", "lab.authority",
           %{"job_id" => "second", "worker_id" => "b"}}
      },
      command("set_capacity", "lab.pool", %{"value" => 2}),
      grant("b", "second"),
      %{
        label: "Resize below two held permits rejected",
        action: {:reject, "set_capacity", "lab.pool", %{"value" => 1}}
      },
      dispatch("b", "second"),
      release(),
      barrier(:two_jobs_done)
    ]

  def steps("S07"),
    do:
      clean() ++
        [
          command("restart_sink", "lab.sink"),
          barrier(:reopened),
          command("retry_authorized", "lab.worker-a", %{"job_id" => "job"}),
          barrier(:duplicate_done)
        ]

  def steps("S08"),
    do: [
      submit(),
      hold("a"),
      grant("a"),
      dispatch("a"),
      barrier(:held),
      command("pause_worker", "lab.worker-a"),
      barrier(:unavailable_worker),
      command("resume_worker", "lab.worker-a"),
      release(),
      barrier(:clean_done)
    ]

  def steps("S09"),
    do: [
      submit(),
      hold("a"),
      grant("a"),
      dispatch("a"),
      barrier(:held),
      command("pause_worker", "lab.worker-a"),
      %{label: "Reset and reject the old run request", action: :reset_probe}
    ]

  def steps(_), do: nil

  @doc "Fixed synthetic conflicts through the actual Channel/Store boundary, not user-supplied writes."
  def conflict(variant) do
    before = Store.snapshot()
    record = before.records["job"]

    request =
      record
      |> Map.take([:scope, :operation_key, :epoch, :attempt_id, :owner_incarnation, :payload])
      |> Map.put(:run_id, before.run_id)

    request =
      case variant do
        :payload -> %{request | payload: "Y"}
        :epoch -> %{request | epoch: request.epoch + 1}
        :attempt -> %{request | attempt_id: "wrong-attempt"}
        :owner -> %{request | owner_incarnation: "wrong-owner"}
        :scope -> %{request | operation_key: "wrong-key"}
        :run -> %{request | run_id: "wrong-run"}
      end

    id = Observe.run_id()
    # The run mismatch is rejected at ingress, not forwarded as a Store rejection.
    Channel.submit(%{id: id, pid: self(), worker: "scenario-probe", request: request}, nil)
    %{before: before, message_id: id, variant: variant}
  end

  def barrier(name, previous) do
    store = Store.snapshot()
    pool = Pool.snapshot()
    channel = Channel.snapshot()
    capture = Capture.read()
    kinds = Enum.map(capture.records, & &1.kind)
    # Suspended A is never synchronously sampled; inspect only for applicable barriers.
    a = fn -> Worker.snapshot("a").phase end
    b = fn -> Worker.snapshot("b").phase end

    evidence = %{
      store: store,
      pool: pool,
      channel: channel,
      kinds: kinds,
      a: a,
      b: b,
      records: capture.records
    }

    result = barrier_met?(name, evidence, previous)

    {result,
     %{
       commit_count: store.commit_count,
       held_count: pool.held_count,
       held_messages: length(channel.held),
       pending_messages: channel.pending_count,
       record_version: store.record_version,
       capture_head: capture.head,
       worker_probe:
         if(name == :unavailable_worker and result, do: "unavailable while suspended"),
       evidence_refs: capture.records |> Enum.take(-5) |> Enum.map(& &1.event_id)
     }}
  catch
    :exit, _ -> {false, %{reason: "probe unavailable"}}
  end

  defp barrier_met?(
         :conflict_rejected,
         %{store: store, channel: channel, records: records},
         previous
       ) do
    kind = if previous.variant == :run, do: "ingress_rejected", else: "write_rejected"

    store == previous.before and channel.pending_count == 0 and
      Enum.any?(records, &(&1.kind == kind and &1.fields[:message_id] == previous.message_id))
  end

  defp barrier_met?(:unavailable_worker, %{pool: pool, channel: channel}, _) do
    unavailable =
      try do
        Worker.snapshot("a")
        false
      catch
        :exit, _ -> true
      end

    unavailable and pool.held_count == 1 and length(channel.held) == 1
  end

  defp barrier_met?(:clean_done, %{store: store, pool: pool, a: a}, _),
    do: store.commit_count == 1 and a.() == :done and pool.held_count == 0

  defp barrier_met?(:held, %{channel: channel}, _),
    do: length(channel.held) == 1

  defp barrier_met?(:stale_before_b, %{store: store, channel: channel, kinds: kinds}, _),
    do: store.commit_count == 0 and "write_rejected" in kinds and channel.pending_count == 0

  defp barrier_met?(:stale_done, %{store: store, pool: pool, a: a, b: b}, _),
    do: store.commit_count == 1 and a.() == :rejected and b.() == :done and pool.held_count == 0

  defp barrier_met?(:lost_reply, %{store: store, pool: pool, kinds: kinds, a: a}, _),
    do:
      store.commit_count == 1 and "message_dropped" in kinds and a.() == :unknown and
        pool.held_count == 1

  defp barrier_met?(:reused, %{store: store, pool: pool, kinds: kinds, b: b}, _),
    do:
      store.commit_count == 1 and "duplicate_reused" in kinds and b.() == :done and
        pool.held_count == 1

  defp barrier_met?(:both_done, %{store: store, pool: pool, a: a, b: b}, _),
    do: store.commit_count == 1 and a.() == :done and b.() == :done and pool.held_count == 0

  defp barrier_met?(:paused_mailbox, %{store: store, pool: pool}, _),
    do: store.commit_count == 1 and mailbox("a") > 0 and pool.held_count == 1

  defp barrier_met?(:replacement, %{pool: pool}, previous),
    do: current_inc("a") != previous and current_inc("a") != nil and pool.held_count == 0

  defp barrier_met?(:two_jobs_done, %{store: store, pool: pool, a: a, b: b}, _),
    do: store.commit_count == 2 and a.() == :done and b.() == :done and pool.held_count == 0

  defp barrier_met?(:reopened, %{store: store, kinds: kinds}, _),
    do: store.commit_count == 1 and "store_reopened" in kinds and store.write_gate == "open"

  defp barrier_met?(:duplicate_done, %{store: store, pool: pool, kinds: kinds, a: a}, _),
    do:
      store.commit_count == 1 and "duplicate_reused" in kinds and a.() == :done and
        pool.held_count == 0

  def current_inc(worker) do
    case Process.whereis(Worker.name(worker)) do
      pid when is_pid(pid) -> Observe.incarnation(pid)
      _ -> nil
    end
  end

  defp mailbox(worker) do
    case Process.whereis(Worker.name(worker)) do
      pid when is_pid(pid) ->
        case Process.info(pid, :message_queue_len) do
          {:message_queue_len, count} -> count
          _ -> 0
        end

      _ ->
        0
    end
  end
end
