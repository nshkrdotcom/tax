# 02 — Product and architecture

## User goal and invariant

The engineer should be able to answer: Where am I in the codebase? What is this machine responsible for? Which source implements it? Which physical thing is running now? How does it communicate? What is observed, uncertain, or merely declared? Can I make a supported action happen and see the actual consequences? A manually drawn map is a first-class design, not a promise of automatic extraction. No hardcoded values presented as runtime measurements.

## System-scale map (default page)

```mermaid
flowchart LR
  U[Browser / atlas shell] -->|LiveView intent| W[Endpoint + session]
  W -->|validated request| C[Lab controller]
  W -->|disposable experiment| X[Legacy run worker]
  W -->|read| R[Atlas frame / projection]
  K[Curated graph + catalog + source index] --> R
  P[Pure core models / laws] --> R
  X -->|local fixture calls| L[Ledger / delivery / OTP adapters]
  C --> B[Lab pool / workers / channel / Store]
  L -->|bounded events| O[Observe + Journal]
  B -->|bounded events| O
  O -->|dirty head| R
  S[Read-only self + lab sampler] --> R
  R -->|versioned frame| W
  A[Tax.Supervisor] -. supervises .-> W
  A -. supervises .-> L
  A -. supervises .-> O
  A -. supervises .-> C
```

This is the declared semantic overview, not a list of literal OTP children. The supervision lens below shows actual child relationships with probes. A static graph node may represent a pure library or generated artifact; a browser node is an external actor; neither is counted as an OTP process. Endpoint internals may have multiple processes; report known named processes and aggregate child observations separately rather than pretend it is one PID. No recursive inventory of every OTP internal process is required. Show VM aggregate process count as its own metric and mapped physical coverage count separately.

```text
Tax.Supervisor :one_for_one                   VM process count (measured)
  Phoenix.PubSub (service)   Tax.Registry (service)
  Journal                   TaskSupervisor (<=16 task children)
  Ledger                    Endpoint (transport/session aggregate)
  [new] Lab.Supervisor      [new] Atlas observation sampler/service
    Controller / Runs / run tree / workers / Store / Channel / Pool
```

The diagram is logical; order and actual child IDs come from inspected current supervisor. The Lab is available by default on the loopback development server. The user starts a run explicitly. Tests start it when needed. If unavailable, the graph remains browsable and controls explain why. Fault controls are local only.

## Subsystems and responsibilities

| Stable ID | Includes | Main interactions |
|---|---|---|
| `app` | Overview, VM summary, top-level supervision | Open any subsystem; switch supervision/dataflow lens |
| `web` | Endpoint/router/layout, LiveView session, JS renderer, browser actor | Routes, session state, transport, command requests and frames |
| `knowledge` | Catalog, curated graph, source links, discovery/extractor/matcher | Template lookup, source search/reverse references, candidate review |
| `core` | Model registry, pure kernels, session, inputs, comparison, explorer, projection, preview, new reducer | Source, deterministic frame/model checks, no fabricated PID |
| `runtime` | Experiments, Run, RunWorker, Ledger, Delivery, Registry, PubSub, TaskSupervisor, Supervisor fixtures | Existing command/run controls and lifecycle; live shared Ledger |
| `observation` | Observe, Journal, LocalObservation, new capture/sampler/stream | Retention, gap and metric evidence, read-only diagnostics |
| `lab` | New controlled real fenced-work system | Actual bounded commands and replay |
| `tooling` | Mix tasks, configuration, generated artifacts, experiments and validation scripts | Source-only navigation; CLI descriptions, no shell-execution widget |

Tax.Self is a read-only adapter over the existing application, not a second physical topology. It supplies observations to app/web/runtime/observation and lab services where appropriate. `lab.authority` and `lab.sink` are logical roles of a single Store. `runtime.ledger` admission and GenServer views share one process. Map these explicitly.

## Ownership and dataflow

| Layer | Owns | Never owns |
|---|---|---|
| Curated knowledge | Graph declarations, template IDs, layout, source associations, capability catalog | Live state, invented runtime edges |
| Runtime owners | State, lifecycle, actual supported mutation, guard enforcement | Browser view state |
| Instrumentation | Normalized owner events and independently scoped snapshots, loss counters | Authority or proof of effect from labels |
| Journal/capture/sampler | Retention, bounded history and samples, stream freshness | Domain state or UI selection |
| Pure reducer/projection | Deterministic view of available records, scoped checks, quality | I/O, arbitrary raw state/PIDs, mutation |
| LiveView/JS | Navigation, camera, focus, view/replay cursor, rendering, typed intent | Runtime ownership, code evaluation, synthesized observations |

Use existing Phoenix/LiveView, Elixir, esbuild and vanilla SVG/DOM. No new database, frontend framework, network service, broad runtime tracing or dynamic semantic graph engine. Static declarations may be authored in Python/JSON with deterministic generation. Reuse existing keyed rendering and CSS; extract small components after offline bundling parity exists. Preserve legacy API and tests. Add a separately versioned atlas contract. See [08](08-data-and-transport-contracts.md).

## Reality boundaries

A declared edge describes a relationship; it is not observed delivery. Model/fixture show hypothetical behavior. An accepted observation describes one boundary; collector order is not global causality. A sample is a read at a specific time, not a consistent global cut. A command accepted does not mean its effect happened; command outcome and domain outcome are separate. A timeout does not establish absence; a process DOWN does not revoke authority. Show unsupported and unknown as explicit states. Keep scope, versions and observer identities visible. Avoid measuring the act of sampling as if it were workload.
