defmodule Tax.AtlasTest do
  use ExUnit.Case, async: false
  alias Tax.Atlas.{Capture, Descriptor, Self, SourceLinks}
  alias Tax.Lab.{Storage, StoreLogic}
  alias Tax.Runtime.Observe

  test "remote normalization accepts only supported GitHub forms" do
    for remote <- [
          "https://github.com/nshkrdotcom/tax.git",
          "git@github.com:nshkrdotcom/tax.git",
          "ssh://git@github.com/nshkrdotcom/tax.git",
          "ssh@github.com:nshkrdotcom/tax"
        ] do
      assert SourceLinks.normalize(remote) == "https://github.com/nshkrdotcom/tax"
    end

    for remote <- [
          "https://user:pass@github.com/x/y",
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
    assert {:ok, after_effect} = Capture.frame_at(capture, run, capture.epoch, 1)
    assert after_effect.states["lab.store"].state.count == 1
    assert {:error, :history_unavailable} = Capture.frame_at(capture, run, "other", 1)
    for i <- 2..513, do: Capture.emit(run, "lab.store", "sample", %{i: i}, %{count: 1})
    capped = Capture.read()
    assert capped.head == 512
    assert capped.status == "capped"
    assert capped.dropped == 1
    assert hd(capped.records).event_id == hd(capture.records).event_id
  end
end
