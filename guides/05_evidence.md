# Evidence: model, real command and observation

## Three evidence domains

Tax must never create the impression that an animation establishes a guarantee. Maintain provenance as data and as an always-visible label.

| Domain | What is known | What is not known |
|---|---|---|
| Illustrative walkthrough | A reviewed teaching sequence and declared semantics | whether an executable model or runtime followed it |
| Executable model | Exact values after pure transitions under stated assumptions | whether the implementation conformed, external effects or unmodeled failures |
| Real command / observe | An actual adapter reported a local sampled result | complete world state, hidden effects, causality, durability, global authority |

A bounded exploration result is a fourth evidence *kind*, scoped to a model, alphabet, state cap and depth; it is not an observed event. Independent probes are separate derived comparisons at isolated command barriers. A status of `not_evaluated` is not a pass, failure or unknown boolean; it means no relevant check was performed.

## Correlation

One operation may have a logical operation key, attempt identity, authority scope, epoch, payload identity, run ID and individual event identity. These are not interchangeable. The current local fixtures use the stable catalog mechanism ID and a fresh cryptographically random run ID. The shared heartbeat uses the explicit label `shared-ledger` and journal epoch to distinguish collector restarts. Each event is stamped with `journal_epoch`, collector `seq` and `event_id = epoch:seq` by the journal. Per-event `observer`, source, revision, descriptor version and a curated source-anchor ID are included. The anchor is an adapter association, not an instruction-level trace. Admission, GenServer and delivery probes explicitly refer to the previous accepted sample. Other adapters may have no causal references. A missing or evicted parent is not replaced or inferred from sequence order. Wall time is informational and can move. Collector sequence orders accepted append operations in this journal, not events across a distributed system.

```mermaid
flowchart LR
  C[Pure transition result] -->|model adapter| MF[Modeled frame]
  R[Actual local boundary] -->|sample + metadata| E[Observation]
  E --> J[Journal: epoch / sequence / retention]
  J --> O[Filtered retained window]
  MF --> P[Projection]
  O --> P
  P --> I[UI: explicit provenance / separate cursors]
```

`Tax.Runtime.Observe.emit/5` runs only in trusted curated adapters. It emits a `[:tax, :observation]` Telemetry event containing count and mechanism and submits a normalized event to the journal. After a successful append, `[:tax, :observation, :accepted]` carries the stamped event. Only the local test fixture attaches a synchronous barrier handler; ordinary commands have no artificial delays. The journal is directly called at a bounded rate. It retains up to 256 records globally, exposes accepted head/retained/evicted counts, and starts a new epoch on restart. `evicted` counts ingested records no longer retained, not all missing runtime activity. Filtered sequence gaps may be unrelated mechanism events. A caller timeout or observation ingestion failure is not proof a transition did not occur. An unavailable journal is surfaced as such.

## The two live paths

### Explicit command

A LiveView intent names only a curated mechanism/scenario. The server looks it up, generates a run ID, starts a bounded `Task.Supervisor` child, and runs an allowlisted adapter. Admission uses a real isolated GenServer around the pure Admission transition; Delivery uses a real isolated gen_statem; other adapters run real OTP primitives. Events record facts after calls return or state is sampled. The task reports success/failure separately from the observation history. A run has a 10-second deadline; cancel and selection changes terminate local work, not external effects. A worker monitors its owning session through a short-lived watcher, so abrupt view death also stops it. Run mode filters to the selected run, and other sessions cannot submit arbitrary commands. Its independently refreshed retained window is also used for export in other modes. Capture records include bounded accepted IDs; loss, unavailable journal, epoch mismatch, missing parents or incomplete samples latch an observation gap. A no-gap indicator is not a completeness claim.

### Already-running mechanism

The named ledger exists before the UI. Every 2.5 seconds the local demonstration toggles a heartbeat permit through the same pure core. `handle_continue` samples the installed state and emits events for both GenServer and admission cards. A user can also pulse the shared lab through an allowlisted command. The ledger owner executes acquire and conditional release in a single callback with a fresh key; duplicate or denied acquisitions are never released. Both cards report the same owner incarnation and ordered actual transition values (the intermediate value is not a second independently sampled installed state). A rejected runner command is distinct from a missing independent probe or an unexpected adapter reply; a rejected action without a graph node does not fabricate an event. Observe mode reads the latest matching retained history, regardless of which browser initiated the work. It may display a mix of runs; context exposes individual run identity. A source-level change or journal restart invalidates any assumption of continuity. No automatic conversion of observed samples into complete model state is attempted.

### Dogfood the workbench itself

The LiveView sample captures `Process.info(self(), :message_queue_len)` on a real explicit input handler. It records the number, not message content. The journal sample reads actual head/retained/evicted metadata before appending its own record. Poll and publish do not emit observations. This prevents observer feedback loops. Sampling overhead perturbs a real system; the number is a point observation, not a queue-latency distribution. The live demo does not claim insight into all Phoenix internals.

## Observation versus inference

A later adapter can enrich the epistemic panel with a scoped observation fact and compare it to the declared model. Use a small evidence lattice rather than a single confidence number: `observed`, `inferred_with_rule`, `modeled`, `declared`, `unknown`, `contradicted`. Store inference rules, premises and source event IDs. A model state can be exact; an observed state is a partial map with missing fields. If multiple model states are compatible with the observations, retain the alternatives or say unknown. Do not invent a transition to connect two events. `Process.info` snapshots and telemetry metrics are not application-level atomic reads unless a real boundary provides that guarantee.

## Retention and transport roadmap

Poll at 1 Hz for observed modes and for an existing run manifest even in model mode. A small fixed snapshot is simple and minimizes push fanout. The renderer rebuilds the surface on updates; its DOM state is deliberately small. When measured overhead warrants it, move to revisioned deltas, explicit cursor acknowledgements, a capped subscription queue and loss markers. Use PubSub as an invalidation signal only; the journal remains a source of retained records. Introduce per-run quotas and durable storage if needed. Production capture needs authorization, explicit node consent, field allowlists, budgets, retention policy, redaction and removal. Never default to tracing every call or message. Independent probes must verify any claim about real effects rather than trusting the application-authored event alone.
