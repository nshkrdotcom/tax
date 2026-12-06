# 07 — Runtime instrumentation and actual bindings

## Four interfaces

One thin facade `Tax.Instrument` (proposed): `metadata(logical_id)`, `snapshot(physical_ref, context)`, `emit(observation)`, `command(request, context)`. Metadata declares runtime kind, adapter, allowed fields/units, source refs, observation coverage and command capability/preconditions. Snapshot reads bounded sanitized owner or OTP metadata; result contains physical ID, incarnation, observer, time, fields, quality and explicit unavailable reason. Emit takes normalized trusted reports through collector; command delegates only to allowlisted owners. No generic `apply`, raw state dumps, client PID, user-created atoms, browser-supplied module, arbitrary shell, evaluator or unrestricted tracing. Add behavior only if multiple adapters justify it. No telemetry callback may block on UI or mutate domain authority.

```mermaid
sequenceDiagram
  participant UI as Atlas UI
  participant LV as AtlasLive
  participant G as Typed gateway
  participant O as Actual owner
  participant J as Journal/capture
  participant S as Independent sampler
  UI->>LV: command request + current context
  LV->>G: validate scope/capability
  G->>O: serialized supported operation
  O-->>G: acceptance or outcome
  O->>J: normalized post-boundary report
  S->>O: bounded read-only snapshot
  S->>J: selected independent observation (lab capture only)
  J-->>LV: coalesced dirty head
  LV-->>UI: authoritative frame + command status
```

No optimistic domain state update: request pending indicator only. Read-only refresh and navigation may be repeated; mutation never automatically resent. Existing legacy commands maintain their behavior. Shared lab commands are isolated; self inspection is read-only. Existing pulse/real fixture controls link to legacy card or typed fixed wrapper preserving owner/run semantics. Do not expose general controls for actual Tax supervisor, endpoint, Registry or Journal.

## Actual self surfaces and adapter mapping

Use explicit trusted lookup for known registered processes and supervised children. Identity includes VM boot and generation; resolve server-side, verify before/after probe; if changed mark unavailable and resample. `Observe.incarnation/1` already hashes VM boot+PID; extend generation where needed so reuse never aliases. No PID strings sent as targets; optional diagnostic display. Aggregate identity distinct from process identity. Do not inspect raw socket assigns or mailbox contents. Runtime values only allowlisted. Existing `Ledger.snapshot/1` is bounded call; preserve its owner. Explicit hooks in LiveView for sanitized session aggregate use monitor registration and unregister/monitor cleanup; cap visible entries, count omitted. Do not expose user inputs, secrets, tokens or arbitrary payload. Add `Tax.Self` adapter with metadata and snapshot functions (no command except explicitly delegated legacy operations in legacy route).

| Role | Real binding / observation | Fields and caveats |
|---|---|---|
| app / supervisor | `Tax.Application`, `Supervisor.which_children(Tax.Supervisor)` in bounded worker; VM `:erlang.system_info` and `:erlang.memory` | strategy declared, actual children, count, total bytes, uptime, VM boot; service aggregates not counted as PID |
| runtime.ledger | named `Tax.Runtime.Ledger`, `Ledger.snapshot/1`, owner pulse and heartbeat reports | actual held keys/count, capacity, demo enabled; two legacy aliases once; pulse transition report distinct from independent snapshot |
| runtime.task-supervisor | `Task.Supervisor.children`, `Supervisor.count_children` bounded | active/total/max 16, capacity; run children selected via explicit registry not PID enumeration |
| runtime.registry | known `Tax.Registry` service and fixed known scoped key lookups; `Registry.count/1` bounded | entry count, key owner match only for fixture, no arbitrary key/value dump; partitions not fake individual actors |
| runtime.pubsub | known service, explicit instrumented publish/receive in experiments and stream | delivery reports and bounded counts only; no complete subscribers/traffic unless instrumented |
| runtime.run / worker | `RunWorker.start`, WorkbenchLive start/finish/cancel, explicit monitor registry | opaque run, owning session alias, deadline/state, retained manifest, comparison independent probe; ephemeral list cap |
| runtime.delivery | isolated `Delivery.start_link` within actual experiment, `snapshot` and lifecycle | phase and fixture evidence clearly labeled, process only while alive, old observations historical |
| runtime.supervisor fixture | actual fixture `Supervisor.which_children`, old/new IDs, monitor/observed replacement | actual temporary children; no persistent fictitious supervisor |
| observation.journal | add bounded metadata read (`epoch`, `head`, `retained`, `evicted`); actual named process | retained legacy ring, capture metadata, memory/mailbox; no sample append |
| observation.observe | explicit accepted/dropped counters, emission schema/version, boot ID | accepted vs attempted and unavailable when not tracked; no process identity if library |
| observation.local-read | `LocalObservation.read/4` config presence bool only | policy/limits, token never displayed; static library |
| web.endpoint | known endpoint supervisor/transport service and safe aggregate counts if adapter supports | endpoint availability, aggregate status; no raw connections/request bodies |
| web.session | registered sanitized `AtlasLive`/`WorkbenchLive` metadata and own `Process.info` | opaque session ID, mode/route category, mailbox len, actual sample age, bounded total and visible entries |
| web.renderer | client connection state, actual applied frame watermark | browser-local state, not server process; no manufactured network latency |
| core/knowledge/tooling | static descriptor/source/model outputs | no runtime PID, no fake resource chart; explicit code-only |

New runtime hooks at `Ledger.handle_call`/pulse/heartbeat and experiments should retain correct owner vs adapter observation. Don't change atomic pulse into two owner callbacks. For new composite events avoid doubling state or causal counts for aliases. Use one physical record plus logical references. Existing Journal ring and legacy observation semantics remain unchanged; old shared ledger produces two legacy card records, atlas coalesces physical state by owner/sample/correlation without falsely claiming two occurrences. If reliable physical correlation is missing, do not deduplicate event counts by guess: distinguish reports from occurrences. For Self use metadata and sampled fields rather than emit periodic journal events; no recursive sampler→journal→sampler traffic. Legacy explicit journal/LiveView sample behavior remains legacy-only.

## Sampler and streaming

Add one bounded `Tax.Runtime.Sampler`/observation service under root or Lab supervision as appropriate; one coordinator for Self + lab with independently scoped probes, no duplicate samplers. Sample visible/required primary components at target 250 ms, skip if previous in flight, max four concurrent probes and 100 ms probe deadline. `Process.info/2` allowlisted mailbox length (messages), memory bytes, cumulative reductions, status; OTP `:sys.get_status` bounded/sanitized only where useful, suspension distinct from scheduler status. Never synchronous normal call on suspended worker. Use bounded supervised probe tasks (separate cap or accounted task capacity) with monitor/deadline and cleanup, no mailbox accumulation. Avoid competing with existing 16 fixture tasks without explicit budget. Store snapshot through actual owner; verify version/run/incarnation. VM metric read safe aggregate. Histories 60 points per metric/physical incarnation, timestamp and actual unit. Rate only positive time difference and same incarnation; restart discontinuity. Sample failure null + reason, stale last value labeled (not actual). Stale threshold configurable e.g. >3 sample intervals, not performance guarantee. No interpolation. Subscriptions only when connected/visible or barrier needs, release on disconnect/termination, coalesce shared subscriptions; cap group dynamic entries. Lab capture selected meaningful samples (not every 250ms). Self snapshots never append legacy Journal.

New lab accepted events notify dirty head via existing PubSub; one coalesced flush per socket 50–100 ms target, at most 10 full frames/sec. Sampler update can notify dirty sample watermark. Frames bounded e.g. 256 KiB, paginated trace/source descriptors, prefer current view and summary if too large, explicit truncation. Maintain at most one pending dirty flush, no unbounded push queue. Reconnect read fresh context, discard stale stream frames, fetch capture page as needed; separate dropped presentation updates vs missing capture records. Legacy 1Hz per-card poll remains. Limits are defaults to measure, not latency guarantees. Instrumentation event max 8 KiB and parents max 8; source excerpt static and bounded. Record attempted/accepted/dropped and gap reason; observation timeout must not silently imply domain failure. Instrumentation can't block owner indefinitely; avoid synchronous collector in hot callback; bounded nonblocking handoff or bounded wait with explicit loss and no retry, preserve authoritative owner state. No automatic trace all.

## Acceptance instrumentation checks

Independently sample actual processes at barriers; `send` return doesn't prove receipt, label doesn't prove effect, monitor DOWN doesn't revoke authority, timeout doesn't prove drop. Use actual Store/Pool state and file read for lab. Force sampler timeout, PID replacement, capture cap, Journal restart, slow browser, disconnected client. Verify no observation feedback (heartbeat off, no explicit legacy sample, Journal head unchanged by Self samples). Assert physical aliases counted once, new incarnation not inheriting history, read-only probes no mutation, source links map actual hook. Record measured overhead with sampler on/off (reductions, latency, event rate) at bounded lab load; tune budgets from evidence. See [12](12-acceptance-and-validation.md).
