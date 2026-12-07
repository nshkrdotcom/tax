defmodule Tax.AtlasTest do
  use ExUnit.Case, async: false
  alias Tax.Atlas.{Capture, Descriptor, Evidence, Sampler, Self, SourceLinks, Transport}
  alias Tax.Lab.{Storage, StoreLogic}
  alias Tax.Runtime.Observe

  test "remote normalization accepts only supported GitHub forms" do
    for remote <- [
          "https://github.com/nshkrdotcom/tax.git",
          "git@github.com:nshkrdotcom/tax.git",
          "ssh://git@github.com/nshkrdotcom/tax.git",
          "ssh://github.com:22/nshkrdotcom/tax/",
          "github.com:nshkrdotcom/tax",
          "git://github.com/nshkrdotcom/tax.git"
        ] do
      assert SourceLinks.normalize(remote) == "https://github.com/nshkrdotcom/tax"
    end

    for remote <- [
          "https://user:pass@github.com/x/y",
          "ssh@github.com:nshkrdotcom/tax",
          "ssh://git@github.com:2222/x/y",
          "https://github.com/x/y?query=bad",
          "https://github.com.evil.test/x/y",
          "file:///tmp/x",
          "https://github.com/x/../y",
          nil
        ] do
      refute SourceLinks.normalize(remote)
    end

    source = hd(Descriptor.document()["sources"])

    meta = %{
      files: %{source["path"] => "committed"},
      repository: "https://github.com/nshkrdotcom/tax",
      revision: String.duplicate("a", 40)
    }

    assert SourceLinks.location(source, meta).url =~ "/blob/" <> meta.revision <> "/"

    assert SourceLinks.location(source, %{meta | files: %{source["path"] => "local_only"}}).url ==
             nil
  end

  test "graph aliases refer to one physical owner; static code has no controls" do
    assert Descriptor.node("lab.store")["physical_id"] ==
             Descriptor.node("lab.authority")["physical_id"]

    assert Descriptor.node("lab.sink")["physical_id"] == "lab.store"
    assert Descriptor.node("core.raft")["physical_id"] == nil
    assert Descriptor.node("core.raft")["capabilities"] == []

    assert Self.sample()["runtime.ledger"].incarnation_id ==
             Observe.incarnation(Process.whereis(Tax.Runtime.Ledger))
  end

  test "pure guard rejects stale, future, wrong owner, conflict; retries reuse stable effect" do
    s = StoreLogic.new("run")
    assert {:ok, s, a} = StoreLogic.activate(s, "job", 0, "attempt-a", "owner-a", "X")
    assert {:ok, s, b} = StoreLogic.activate(s, "job", 1, "attempt-b", "owner-b", "X")
    req = fn r -> Map.put(r, :run_id, "run") end
    assert {:error, :stale_authority} = StoreLogic.commit(s, req.(a))
    assert {:error, :stale_authority} = StoreLogic.commit(s, %{req.(b) | epoch: 3})

    assert {:error, :stale_authority} =
             StoreLogic.commit(s, %{req.(b) | owner_incarnation: "other"})

    assert {:error, :stale_authority} = StoreLogic.commit(s, %{req.(b) | attempt_id: "other"})
    assert {:error, :payload_conflict} = StoreLogic.commit(s, %{req.(b) | payload: "Y"})
    assert s.commit_count == 0
    assert {:ok, committed, :effect_committed, effect} = StoreLogic.commit(s, req.(b))
    assert {:ok, ^committed, :duplicate_reused, ^effect} = StoreLogic.commit(committed, req.(b))

    assert {:error, :payload_conflict} =
             StoreLogic.activate(committed, "job", 2, "next", "owner", "Y")

    assert committed.commit_count == 1
  end

  test "synced file validates exact run, authority, version and effect" do
    dir = Path.join(System.tmp_dir!(), "tax-storage-test-" <> Observe.run_id())
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    path = Path.join(dir, "record.json")
    initial = StoreLogic.new("run")
    assert :ok = Storage.write(path, initial)
    assert {:ok, ^initial} = Storage.read(path, "run")
    assert {:ok, active, record} = StoreLogic.activate(initial, "job", 0, "attempt", "owner", "X")

    assert {:ok, committed, :effect_committed, _} =
             StoreLogic.commit(active, Map.put(record, :run_id, "run"))

    assert :ok = Storage.write(path, committed)
    assert {:ok, ^committed} = Storage.read(path, "run")
    assert {:error, _} = Storage.read(path, "other")
    File.write!(path, "corrupt")
    assert {:error, _} = Storage.read(path, "run")
  end

  test "prefix replay never contains future evidence and caps without evicting earlier records" do
    run = Observe.run_id()

    assert :ok =
             Capture.reset(run, %{
               "lab.store" => %{state: %{count: 0}, incarnation_id: "baseline"}
             })

    assert is_binary(Capture.emit(run, "lab.store", "effect_committed", %{}, %{count: 1}))
    capture = Capture.read()
    assert {:ok, initial} = Capture.frame_at(capture, run, capture.epoch, 0)
    assert initial.events == []
    assert initial.states["lab.store"].state.count == 0
    assert Enum.all?(initial.lifecycle, &(&1.position == 0))

    assert [%{incarnation_id: "baseline", position: 0, evidence_position: 0}] =
             initial.incarnation_positions

    assert {:ok, after_effect} = Capture.frame_at(capture, run, capture.epoch, 1)
    assert after_effect.states["lab.store"].state.count == 1

    assert Enum.any?(
             after_effect.lifecycle,
             &(&1.incarnation_id == "baseline" and &1.position == 1)
           )

    assert Enum.any?(
             after_effect.incarnation_positions,
             &(&1.incarnation_id == "baseline" and &1.position == 0)
           )

    assert Enum.any?(
             after_effect.incarnation_positions,
             &(&1.incarnation_id == Observe.incarnation(self()) and &1.position == 1)
           )

    assert {:error, :history_unavailable} = Capture.frame_at(capture, run, "other", 1)
    for i <- 2..513, do: Capture.emit(run, "lab.store", "snapshot", %{i: i}, %{count: 1})
    capped = Capture.read()
    assert capped.head == 512
    assert capped.status == "capped"
    assert capped.dropped == 1
    assert hd(capped.records).event_id == hd(capture.records).event_id
  end

  test "capture sequence gaps, missing parents and duplicate acceptance are explicit" do
    run = Observe.run_id()
    assert :ok = Capture.reset(Observe.run_id(), %{})
    assert nil == Capture.emit(run, "lab.pool", "snapshot", %{}, %{})
    assert :ok = Capture.reset(run, %{})
    assert is_binary(Capture.emit(run, "lab.pool", "snapshot", %{}, %{}, parents: ["missing"]))
    capture = Capture.read()
    [event] = capture.records
    assert event.local_seq == 2
    assert event.capture_pos == 1
    assert event.producer_gap == %{from: 1, to: 1}
    assert event.missing_parents == ["missing"]
    assert capture.gap_count == 1
    assert nil == GenServer.call(Capture, {:append, event})
    assert Capture.read().rejected == 1
    for i <- 1..80, do: Capture.emit(run, "lab.pool", "snapshot", %{i: i}, %{})
    latest = Capture.read()
    page = Capture.page(latest, latest.head, latest.head)
    assert length(page.events) <= 64
    assert page.bytes <= 128 * 1024
    assert List.last(page.events).capture_pos == latest.head
    assert Capture.page(latest, latest.head, page.older).ending == page.first - 1
    assert nil == Capture.page(latest, 1, 2)

    assert {:error, :history_unavailable} =
             Capture.frame_at(latest, run, latest.epoch, latest.head + 1)
  end

  test "exact authority projection rejects mutated effect evidence and cannot see future commit" do
    run = Observe.run_id()
    initial = StoreLogic.new(run)

    assert :ok =
             Capture.reset(run, %{"lab.store" => %{state: initial, incarnation_id: "baseline"}})

    assert {:ok, active, authority} =
             StoreLogic.activate(initial, "job", 0, "attempt", "owner", "X")

    request = Map.put(authority, :run_id, run)

    before = %{
      authority: authority,
      commit_count: active.commit_count,
      record_version: active.record_version
    }

    assert is_binary(Capture.emit(run, "lab.store", "authority_activated", authority, active))
    assert {:ok, committed, :effect_committed, effect} = StoreLogic.commit(active, request)

    assert is_binary(
             Capture.emit(
               run,
               "lab.store",
               "effect_committed",
               %{request: request, before: before, outcome: effect},
               committed
             )
           )

    capture = Capture.read()
    law = fn c, pos -> Enum.find(Evidence.project(c, %{}, pos).laws, &(&1.law_id == "L3")) end
    assert law.(capture, 1).status == "not_evaluated"
    assert law.(capture, 2).status == "passed"
    [activation, commit] = capture.records
    mutated = put_in(commit.fields.request.epoch, request.epoch + 1)
    assert law.(%{capture | records: [activation, mutated]}, 2).status == "violated"
    missing = put_in(commit.fields.before.authority, nil)
    assert law.(%{capture | records: [activation, missing]}, 2).status != "passed"
    assert law.(%{capture | discontinuity: "lost prior history"}, 2).status == "unknown"
  end

  test "trailing rejected reports make the head incomplete without adding a fake event" do
    run = Observe.run_id()
    assert :ok = Capture.reset(run, %{})
    assert is_binary(Capture.emit(run, "lab.pool", "snapshot", %{}, %{}))
    capture = Capture.read()
    assert nil == Capture.emit(run, "lab.pool", "not_a_declared_kind", %{}, %{})
    latest = Capture.read()
    assert latest.head == capture.head
    assert latest.records == capture.records
    assert Capture.prefix_quality(latest, latest.records, latest.head).collector_loss
    refute Capture.prefix_quality(latest, [], 0).collector_loss

    assert {:error, :sample_scope_changed} =
             Capture.record_samples(run, latest.epoch, latest.head, %{})

    [event] = latest.records
    invalid = %{latest | records: [%{event | capture_pos: 2}]}
    assert {:error, :history_unavailable} = Capture.frame_at(invalid, run, latest.epoch, 1)
  end

  test "subsystem totals count the three Store roles only once" do
    sample = %{
      physical_instance_id: "lab.store",
      incarnation_id: "one-owner",
      runtime_status: "running",
      state: %{},
      metrics: %{memory: 1024}
    }

    totals = Sampler.group_totals(%{"lab.store" => sample})
    assert totals["lab"].mapped_processes == 1
    assert totals["lab"].memory_bytes == 1024
    assert totals["lab"].memory_sampled_count == 1
  end

  test "sample delivery requires another credit after each notification" do
    first = make_ref()
    assert :ok = Sampler.arm(first)
    assert_receive {:atlas_sample, ^first}, 5_000
    refute_receive {:atlas_sample, _}, 1_200
    second = make_ref()
    assert :ok = Sampler.arm(second)
    assert_receive {:atlas_sample, ^second}, 5_000
  end

  test "oversize delivery explicitly withdraws evidence instead of truncating it" do
    frame = %{
      mode: "live",
      frame_id: "sample",
      context: %{run_id: "run"},
      instances: %{"owner" => String.duplicate("x", 1024 * 1024)}
    }

    unavailable = Transport.frame(frame)
    assert unavailable.context == frame.context
    assert unavailable.instances == %{}
    assert unavailable.provenance == "declared"
    assert unavailable.quality.status =~ "transport budget"
    assert Transport.export(%{data: String.duplicate("x", 5 * 1024 * 1024)}).ok == false
  end

  test "retained metric history excludes later positions and separates incarnations" do
    point = fn inc, time, value ->
      %{incarnation_id: inc, sample_at_ms: time, metrics: %{memory: value}}
    end

    capture = %{
      independent_samples: [
        %{position: 3, instances: %{"lab.store" => point.("new", 300, 2048)}},
        %{position: 1, instances: %{"lab.store" => point.("old", 100, 1024)}}
      ]
    }

    assert [old] = Capture.metric_history(capture, 1)
    assert old.incarnation_id == "old"
    assert old.unit == "bytes"
    assert [%{position: 1, value: 1024}] = old.samples
    assert length(Capture.metric_history(capture, 3)) == 2
    assert Capture.metric_history(capture, 0) == []
  end
end
