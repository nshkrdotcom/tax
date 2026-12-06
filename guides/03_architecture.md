# Architecture: a functional core with deliberate OTP boundaries

## Decision

Use one Phoenix application with a vanilla JS/SVG renderer hosted by a LiveView hook. Use no React, Ecto, broker, graph database, vector database, external AI, or cluster in the spike. A single mix application makes the integration surface small. The core uses ordinary immutable Elixir values and pure functions, independently callable from a CLI or test.

```mermaid
flowchart TB
  B[Browser: SVG, controls, inspector] -->|validated intent| LV[LiveView connection]
  LV --> S[Pure Session reducer]
  S --> C[Catalog descriptors]
  S --> M[Pure Model: initial / step / laws]
  C --> X[Pure Projection]
  M --> X
  LV --> X
  X -->|view payload| B
  LV -->|known run| TS[Task.Supervisor]
  TS --> E[Experiments: actual local OTP]
  E --> G[GenServer / gen_statem / task / registry / pubsub]
  G -->|adapter samples| O[Observe]
  O --> J[Bounded Journal]
  J -->|poll retained observations| LV
  D[Shared ledger heartbeat] --> O
  K[Trusted local syntax extractor] --> R[Candidate matcher]
  R --> C
```

The graph's arrows are dependencies or dataflows, not a claim about deployment boundaries. `Tax.Knowledge` is logically separate from `Tax.Runtime`. The catalog is reviewed declarative semantics; the journal is observation data. Neither may silently promote a candidate to established behavior.

## Functional core

| Module | Input | Output | Effects? |
|---|---|---|---|
| `Tax.Core.Admission` | state, acquire/release key | next state, fact, local law values | none |
| `Tax.Core.Delivery` | lifecycle, action | next phase/evidence, fact | none |
| `Tax.Core.Fence` | epoch/effects, commit or advance | next state, decision fact | none |
| `Tax.Core.Raft` | fixed-voter abstraction, election action | term/votes/leaders, fact | none |
| `Tax.Core.TwoPhase` | participant/coordinator values, action | new model state and fact | none |
| `Tax.Core.Paxos` | promises/accepted/ballot state, action | new state and fact | none |
| `Tax.Core.Model` | catalog card, scenario | ordered frames with scoped predicates | none |
| `Tax.Core.Session` | previous selection/cursor, intent | clamped immutable selection | none |
| `Tax.Core.Explorer` | card, depth, state bound | finite exploration result | none |
| `Tax.Core.Projection` | descriptor summary, session, normalized context | JSON-safe view map | none |
| `Tax.Knowledge.Matcher` | pre-extracted features | ranked candidates, matched/missing evidence | none |

The core never reads a process dictionary, PID, clock, random generator, database, filesystem, socket or environment. Clock, run identity, process ownership, scheduler, IO, event ingestion, observation loss and browser timing belong outside. Pure transitions produce facts; facts become **observed** events only when an effect adapter has actually executed and sampled its boundary. A modeled fact is not an observed fact.

### Transition interface

```elixir
@callback initial() :: map()
@callback step(map(), map()) :: {:ok, map(), map()} | {:error, :invalid_action}
@callback laws(map()) :: %{String.t() => boolean()}
```

This interface is implemented conventionally by the six pure models; the next iteration can declare an explicit behavior and typed state structs after schemas stabilize. `Admission.initial/1` additionally accepts capacity. Commands use known string tags; no dynamic atom/module conversion. The return fact includes a node ID and label. The transition owns the node mapping, not the JS renderer. Invalid actions retain state in the scenario adapter, produce a nil-node diagnostic, and do not mark a law as passed. The explorer treats rejected actions as disabled. State predicates are not temporal proof obligations.

### Effect architecture

```mermaid
sequenceDiagram
  participant UI as Browser
  participant LV as LiveView
  participant T as TaskSupervisor child
  participant G as GenServer ledger
  participant P as Pure Admission
  participant J as Journal
  UI->>LV: run selected scenario
  LV->>T: spawn finite fixture, run ID
  T->>G: command(acquire, A)
  G->>P: step(state, command)
  P-->>G: next value + fact
  G-->>T: reply / sampled value
  T->>J: append observed event
  LV->>J: read selected run
  J-->>LV: retained events + epoch + head + eviction
  LV-->>UI: projection payload
```

`Ledger` stores the value and serializes commands; it has no special implementation semantics beyond the pure reducer. `Delivery` uses a real `:gen_statem` because lifecycle phase is meaningful and callback transitions are the teaching subject. The phase names and data remain explicit; the demo does not introduce a GenServer for every abstraction. `Journal` owns one finite queue and monotonically increasing sequence within a collector epoch. The shell owns timestamps and run IDs. Task supervision bounds active experiments and monitors result delivery. LiveView is naturally a connection process; it owns per-connection selection and polls only when in real or observe mode.

## Actual application supervision tree

```text
Tax.Supervisor (one_for_one)
├── Tax.PubSub                   library-managed subscriptions
├── Tax.Registry                 unique local keys
├── Tax.Runtime.Journal          finite shared observation history
├── Tax.TaskSupervisor           bounded active experiment children
├── Tax.Runtime.Ledger            named shared lab, optional heartbeat
└── TaxWeb.Endpoint              Bandit/Phoenix connection infrastructure
    └── LiveView processes       managed by Phoenix, not our children directly
```

The Registry and PubSub serve actual fixture experiments and Phoenix needs PubSub. They are not proposed as custom cluster authority or event transport. The application heartbeat uses the existing ledger process and a self-timer, rather than an additional permanent process. Isolated experiments start a local process/tree inside a supervised task and clean up on completion. No scheduler manipulation or failure injection targets the application's own infrastructure. Full justification and state machines are in `docs/design/02_runtime_machines.md`.

## Why the catalog is not an OTP server

The curated JSON is an immutable compile-time external resource. This avoids a process, database, cache invalidation protocol and live reload semantics. The build script includes exact line snippets and SHA-256 for each anchor. Changes require regeneration/recompilation. Search is over immutable records. A future indexer owns persistence only if measured scale requires it. LiveView never reads arbitrary paths.

## Boundaries for subsequent implementation

- A `Tax.Project` port will map project/revision to curated or generated instances. For now the sole project is this repository.
- A `Tax.SourceIndex` port will supply symbol and content identities. For now the build script embeds known anchors.
- An `EvidenceStore` behavior may replace the journal with append/read/tail contracts after persistence and loss semantics are specified. Do not quietly convert the in-memory journal to a durable audit record.
- A model adapter can export to ExTLA or another formal backend without changing the renderer. Preserve a stable event/state interchange contract and model version. The tiny finite explorer is a fallback, not the start of a general verification framework.
- A runtime observation adapter may collect from a different process/node only after explicit authorization, filtering, redaction, sampling, budgets and version mapping. Do not embed arbitrary tracing in the UI.
