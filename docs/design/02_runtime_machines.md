# TAX-SPEC-002 — Runtime state machines and ownership

**Status:** skeleton design; code paths supplied, BEAM execution pending. States below distinguish actual explicit phases from conceptual lifecycle models. Do not add a `gen_statem` for every table.

## Process ownership decision table

| Process/resource | Reason for process | Owns | Does not own | Failure consequence |
|---|---|---|---|---|
| `Tax.Supervisor` | OTP child lifecycle | children and restart strategy | application business state | app tree restart policy |
| `Tax.PubSub` | Phoenix requirement and actual fixture delivery | subscription infrastructure | durable message log, authority | transient delivery gaps |
| `Tax.Registry` | demonstration of local name registration | unique local keys | cluster ownership/leases | names lost/re-established |
| `Tax.Runtime.Journal` | one finite shared serial observation store | epoch, sequence, queue | business effects, authoritative global order | all retained events lost; new epoch |
| `Tax.TaskSupervisor` | temporary local work lifecycle | active task children | semantic laws, session cursor | task result unavailable |
| `Tax.Runtime.Ledger` | stateful local serialization | Admission value, optional demo timer | distributed authority, durability | local model resets |
| isolated `Ledger` | test actual GenServer behavior | per-run local state | shared ledger | run fails; cleanup |
| isolated `Delivery` | explicit lifecycle transition teaching subject | phase/data | real external effect | run fails; cleanup |
| isolated supervisor | safe actual restart experiment | fixture child lifecycle | Tax main app | fixture result fails |
| LiveView process | Phoenix connection/session | card, model cursor, mode, task ref/status | catalog, shared business state | connection state resets |

Pure models, catalog and matcher need no processes. A process exists only when it owns mutable temporal state, a resource, concurrency, or a lifecycle. The shared ledger timer reuses its existing owner. There is no extra orchestrator daemon, event broker, worker pool per model or custom socket layer.

## M1 — shared ledger shell

The actual GenServer maintains `%{model: Admission.state(), demo: boolean()}`. `Admission` uses a pure value transition. The shell conceptual state is `running` until OTP stops it.

| Event | Guard | Pure transition | Shell effect |
|---|---|---|---|
| call acquire/release | registered command shape | next value or error | reply; install next value |
| call snapshot | always | none | return model value |
| `:demo_tick` | demo true | acquire heartbeat if absent; release if held | install model, schedule continuation |
| continuation | prior tick completed | none | emit post-install sample, schedule one timer |
| stop/restart | OTP lifecycle | fresh initial on new child | no persistence or recovery claim |

```mermaid
stateDiagram-v2
  [*] --> Running
  Running --> Running: command / pure reducer
  Running --> Reporting: demo_tick / install next value
  Reporting --> Running: handle_continue / sample and reschedule
  Running --> [*]: process stops
```

The reporting phase is conceptual; no separate process or `gen_statem` is needed. In `handle_continue`, state is already installed. Observation failure must not alter admission semantics. Only one timer is scheduled per completed heartbeat, not one per UI subscriber. The shared ledger admits at most the two known demonstration keys. A real application would not instrument a hot owner with a synchronous journal call without benchmarking; the spike explicitly accepts this overhead.

## M2 — delivery lifecycle (actual gen_statem)

```mermaid
stateDiagram-v2
  [*] --> Ready
  Ready --> Running: dispatch
  Running --> Unknown: timeout
  Unknown --> Unknown: retry denied
  Running --> Done: confirm fixture evidence
  Unknown --> Done: confirm fixture evidence
  Done --> [*]: fixture cleanup
```

State data: phase, attempts, evidence. Dispatch only from Ready. Timeout is valid only from Running, does not alter attempt count or imply failure. Retry in Unknown is a no-op with explicit denied fact. Confirm is a fixture-supplied positive evidence value. Invalid actions keep state. Done has no automatic retry. The wrapper's callback is `handle_event_function`; it returns `next_state` and reply actions rather than sleeping or scheduling IO. It demonstrates actual OTP state machinery with pure semantics, not a real durable effect.

## M3 — experiment lifecycle

Conceptual per-session task state, implemented with TaskSupervisor and monitor, not a dedicated state machine process.

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> Running: allowlisted run / new run ID
  Idle --> Idle: capacity refused
  Running --> Completed: correlated result
  Running --> Failed: DOWN or adapter error
  Completed --> Idle: next selection/run
  Failed --> Idle: next selection/run
```

Start resolves card and scenario from trusted catalog. The worker starts linked fixture children and cleans them up in `after` blocks. Task monitor/result messages correlate with a private token/ref. Failure is a status, not proof nothing happened. Current skeleton permits task completion after navigation; a production run manifest should associate status by run independently of selection and support cancellation, timeout and expiry. Controls must never cancel arbitrary PIDs. `Task.Supervisor.max_children` limits active task children; nested Task fixture may hit capacity and fail explicitly. No broad scheduler manipulation.

## M4 — journal lifecycle

State `{epoch, seq, queue, retained}`. At startup generate random epoch, `seq=0`, queue empty. Append stamps event with new sequence and timestamp; trim oldest if full. Read filters by mechanism and optional run; no mutation. Restart changes epoch and resets all counters. Invariant `retained <= 256`. `seq` counts successful accepted appends. `evicted = seq-retained` is global within epoch. Filtered sequence gaps do not prove loss. A caller timeout is ambiguous. Journal is not durable or a consensus log. It cannot infer causal parents from acceptance order.

```mermaid
flowchart LR
  A[Append] --> B[Stamp epoch and sequence]
  B --> C{At capacity?}
  C -->|yes| D[Evict oldest]
  C -->|no| E[Retain]
  D --> E
  E --> F[Reply accepted]
  R[Read] --> S[Filter retained records]
```

## M5 — UI session and evidence mode

The pure session is `(card, scenario, frames, cursor)`. Select and scenario reset cursor; seek clamps to valid range. The LiveView shell owns `mode`, selected run, observation snapshot and active task monitor. Model mode displays exact computed state or illustrative fixture; run mode filters retained observations to run; observe mode filters by mechanism across runs. Browser-only inspection and pinned evidence cursor are not server semantic state. Mode changes do not modify the actual fixture's business state. One periodic poll per connected process; in model mode poll does no journal read. An explicit self sample emits one observation; neither polling nor rendering emits one. On reconnect, authoritative server session and journal epoch must be reconciled; stale view state must be visibly identified. The actual restart/reconnect behavior is an acceptance item.

## M6 — future independent conformance lifecycle

Do not implement as part of this spike. A harness-owned run has `planned → validated → executing → collecting → evaluated`, with failed/expired/cancelled/inconclusive outcomes. The harness owns exact law revision, schedule, independent probes, fault barriers and acceptance decision. Application code produces observations but cannot rewrite the acceptance contract. The workbench consumes normalized evidence. Do not claim that command success is conformance.
