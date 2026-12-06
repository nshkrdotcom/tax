# 01 — Baseline review and remaining feature register

## Evidence and scope

Inspected the supplied repository archive at clean Git HEAD `0766493f9198db6f76a1a178f2fe8612d3f06088` (commit subject: Complete next-build local QC, strict lint, CLI hardening and docs). Remote origin is `ssh://git@github.com/nshkrdotcom/tax.git`. The previous product concept evolved from a mechanism catalog into a manually mapped living system with a fenced-work lab. This specification takes the current user direction as controlling: whole-codebase atlas first; complete live widgets and graph traversal; source navigation at every meaningful boundary; preserve existing educational workbench. The bounded real lab remains the demonstration subsystem, not the whole product.

Static commands actually executed during this review:

| Check | Result |
|---|---|
| `git status --short`, `git rev-parse HEAD`, `git config --get remote.origin.url` | Clean checkout; HEAD and origin above |
| `python scripts/verify_catalog.py` | Passed: 14 IDs, 30 source anchors, valid graph/action refs |
| `python scripts/check_source.py` | Passed: 130-file source inventory; catalog SHA-256 `93e951ba4a10d7dad8bf4e6a4b78f54d522bbc6202c6c29227d0347acda5825b` |
| `python scripts/check_preview_parity.py` | Passed: exact embedded reducer export, 19 scenarios, no law verdicts or causal observations |
| `python scripts/check_discovery.py` | Blocked when it invoked `mix tax.extract`: Mix absent |

The checkout's `HANDOFF.md` records local verification on Elixir 1.20.5/OTP 29: 45 ExUnit tests (44 tests and one property), strict Credo, Dialyzer, ExDoc, build, deterministic regeneration, CLI/archive, independent trusted OTP corpus and seven browser suites. Those results are recorded, not independently rerun here. Manual assistive-technology listening remained open. No external GitHub reachability or commit publication was verified. Do not claim a new feature or new host is green on that basis.

## What exists and should survive

- `Tax.Application.start/2` starts PubSub, Registry, Journal, TaskSupervisor (16 children), shared Ledger (optional heartbeat) and Endpoint under one-for-one `Tax.Supervisor`. No `Tax.Lab`, shared lab controller, atlas graph or sampler exists.
- `TaxWeb.Router` has `/` and `/mechanisms/:id`, both `WorkbenchLive`. Root selects admission; no system overview. `WorkbenchLive` owns one card/scenario/model cursor and disposable experiment; 1-second polls read journal by mechanism/run. Its same-card no-op preserves active work. `choose_session/2` cancels on different card/scenario; termination cancels a disposable task. Keep that legacy contract.
- `Tax.Core.Model` maps admission/genserver, delivery, fence, raft, two-phase and paxos to pure kernels (six distinct kernels, seven cards); other cards use illustrative frames. `Session`, `Inputs`, `Explorer`, `Comparison`, `Projection`, `Preview` implement bounded input, model inspection, checks, comparison and canonical frames. No distributed Raft/Paxos/2PC services exist.
- `Tax.Runtime.Experiments` has seven real local fixture adapters: admission/genserver, delivery, task, supervisor, registry, pubsub. Delivery's commit evidence is fixture input, not a real effect. Shared Ledger pulse is owner-serialized; admission/genserver are aliases of one physical ledger. `Run` records command outcome separately from independent sampled state; `RunWorker` watches LiveView owner. `LocalObservation` is bounded opt-in local read, not network monitoring.
- `Observe.emit/6` validates nine mechanism IDs, bounded fields and causal parents, stamps owner/observer incarnation and emits telemetry. `Journal` retains 256 events in memory, same-mechanism same-run earlier retained parents only. No cross-subsystem trace, capture baseline, push or composite replay. Legacy self-samples for LiveView and Journal append observations; new sampler must not create feedback.
- `Tax.Knowledge.Extractor`, `Matcher`, `Discovery` and generated AST index support trusted static source candidates, diagnostics and session-local revision-bound review, not semantic topology recovery. Current discovery inspector shows fact excerpts and candidate links; no complete reverse source graph.
- `scripts/build_catalog.py:src` computes whole-file hash, marker-based excerpt (up to 20 lines) and hardcoded `https://github.com/nshkrdotcom/tax/blob/main/...#L...`. JS displays excerpt and proposed main link. No origin normalization, per-node/per-guard exact association, commit pinning, dirty/stale resolution or robust missing origin state. Existing catalog source URLs are useful baseline, not the requested source atlas.
- `assets/js/workbench.mjs` is a keyed DOM/SVG single-card renderer with graph, sequence, quorum, timeline rows, node knowledge/source/context/discovery, mode badges, input controls, evidence manifest and focus/scrub preservation. It is not a compositional system map. `app.js` receives `tax:state`, reconnect refreshes; `preview/index.html` embeds exported illustrative frames and same renderer. Preserve accessibility and actual provenance.

## Remaining implementation register

Status `NEW` = absent at the baseline; `EXT` = existing partial functionality, extend rather than replace. All release-required rows are open. Each row points into the new spec and a numbered work package (W) and acceptance gate (A). No row implies current execution.

| Gap | Status | Required feature and current shortfall | Spec / work / gate |
|---|---|---|---|
| G01 | NEW | `/` application overview including all major running and static subsystems, live health/counts and uncertainty | 02–04 / W1–3 / A02,A05 |
| G02 | NEW | One curated graph, stable IDs, containment, typed directed connections, atomic groups, cross-subsystem traversal, aliases | 03,08 / W1 / A02 |
| G03 | NEW | Four semantic scales, explicit zoom/drill/up/lateral links, boundary spotlight, per-view camera and selection, deep-link/back/forward | 03–04 / W2 / A03 |
| G04 | EXT | Replace card-only entry with separate atlas shell; preserve original 14 templates, graph/sequence/quorum, input/real run/observe and discovery | 04,13 / W2 / A01,A03 |
| G05 | EXT | Git origin resolution including SSH/scp, HTTPS, ref pin and exact source link verification; missing/dirty/publish status | 06 / W1 / A04 |
| G06 | NEW | Many-to-many source association at graph, edge, port, state, event, guard, widget, control and candidate levels; reverse source search, file/symbol navigation | 06,13 / W1–2 / A04 |
| G07 | EXT | Actual Tax.Self overview and per-role bounded snapshots: supervisor, Registry, PubSub, Ledger, Journal, TaskSupervisor, Endpoint, LiveViews; static code is not a process | 07,13 / W3 / A05,A10 |
| G08 | NEW | Physical ID/incarnation resolution with runtime vs observer distinction; replacement and alias aggregation | 03,07–08 / W1,3 / A02,A05,A09 |
| G09 | EXT | Four instrumentation interfaces metadata/snapshot/events/commands, per-owner reports and independent probes; coverage metadata | 07–08 / W3–4 / A05,A06 |
| G10 | EXT | Coalesced accepted-event PubSub push and bounded sampler with actual units/age, stale/unavailable/overload | 07–08 / W3 / A10,A11 |
| G11 | NEW | Composite InspectionFrame, pure fold, scope/version checks, mode and evidence separation | 08,10 / W1,3 / A06,A09 |
| G12 | NEW | Shared lab controller/run supervisor/Pool/Store/Channel/worker A/B, queue and actual permit ownership | 09 / W4 / A07 |
| G13 | NEW | Activated exact-epoch fencing, owner/attempt checks, real effect/dedup and payload conflict | 09 / W4 / A07 |
| G14 | NEW | Real async channel, held/released/dropped messages, correlation, timeout vs suppression, uncertainty/reconcile | 09–10 / W4 / A07,A08 |
| G15 | NEW | Bounded typed live commands, run/target/incarnation preconditions, lifecycle, faults, scenario barriers | 08–09 / W4 / A08,A12 |
| G16 | NEW | Shared lab survives navigating, replay and disconnected browsers; legacy run still disposable | 03,08–09 / W4 / A12 |
| G17 | NEW | Synced-file persistence profile and supported quiescent Store restart, volatile contrast, failure blocking | 09 / W5 / A13 |
| G18 | NEW | Active capture baseline+prefix, composite causal parents, replay, explicit gap/cap/reset/restart and no future evidence | 08,10 / W5 / A09,A11 |
| G19 | EXT | Circuit cards with ports, stable orthogonal routes, actual edge activity, alias brackets, boundary spotlight | 04–05 / W2,4 / A03,A08 |
| G20 | EXT | Composite timeline swimlanes, independent cursor and selection, causal arrows, actual resource history, event table | 04–05,10 / W2,5 / A03,A09 |
| G21 | NEW | Local belief vs independent evidence, uncertainty and guard inspector, scoped lab laws/history and mutation tests | 05,09–10 / W4–5 / A07,A14 |
| G22 | NEW | Failure/lifecycle, resource and authority lenses, actual typed overlays synchronized across views | 04–05 / W2–5 / A03,A10,A14 |
| G23 | EXT | Widget-complete UX: search, breadcrumbs, source lists, health, commands, errors, disabled reasons, responsive/reduced-motion and AT | 04–06 / W2,6 / A03,A15 |
| G24 | EXT | Single offline renderer for atlas fixture, no live simulation; existing export parity plus atlas generated artifacts | 08,11 / W2,6 / A01,A16 |
| G25 | EXT | Coverage manifest every first-party implementation file, primary surface and important boundary; tests and generated hash checks | 06,12–13 / W1,6 / A02,A04,A16 |
| G26 | EXT | Real two-client/browser lab flows, independent assertions, full host gates and manual AT listening | 12 / W6 / A12,A15–A17 |
| G27 | EXT | Optional export of current composite capture separate from legacy evidence archive; scoped manual JSON (required for release here) | 10 / W5 / A09 |

## Not missing work for this release

Earlier ambitions are explicitly scoped: automatic codebase detection/semantic inference, learned matching, generalized FDL or model compiler, arbitrary remote instrumentation, local multi-node/partition experiments, full distributed protocol implementations, durable multi-run trace store, side-by-side experiment comparison, graphical graph editing, unrestricted debugger, Foundry/ExTLA product integration and incremental generalized indexing are deferred. Existing formal/peer/foundry experiments and local evidence-store tooling remain available as static/tooling entries, not live nodes. Existing bounded exploration is preserved. The atlas can show the source/index revision and candidate review, but does not silently promote candidates or expand general discovery. Compare two points within the same recorded run through the evidence inspector; multi-run comparison is not a hidden release dependency.

The latest design's UX-first sequencing is retained in spirit, but the whole application map and source graph are now part of the earliest UI checkpoint, not a late add-on. For baseline paths, concrete source symbols and all 14 mechanism disposition, see [13](13-codebase-coverage.md).
