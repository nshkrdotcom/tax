# 13 — Codebase coverage and initial curated inventory

This is a complete tracked-path disposition at the baseline, not a claim that all source is instrumented. The target graph uses the nodes below as starting IDs (add containing groups as needed). The source generator must review every association, resolve exact ranges and link backlinks; path-level assignment is not enough for important boundaries. Files that are pure, tooling, tests, docs or generated artifacts are explicitly static. A generated artifact is not a process. New files added during implementation must be assigned to a node and source associations before release. File-level table is generated from the inspected checkout, with manually specified primary module bindings and category assignments for support files. No automatic semantics inference.

## Primary logical roles not represented by a dedicated file

`runtime.registry`, `runtime.pubsub`, `runtime.task-supervisor`, `runtime.supervisor-fixture` derive from actual `Tax.Application.start/2` children and `Tax.Runtime.Experiments.execute/3` branches; map both startup declaration and experiment callsites. `web.browser` is external, `web.session` a bounded aggregate plus dynamic `web.session:<id>`; existing `WorkbenchLive` is disposable-run owner, new `AtlasLive` is not. `app` VM aggregate and supervision are distinct. `runtime.ledger` realizes both admission and genserver, one physical ID; `lab.store` realizes authority+sink. Add explicit new Lab role nodes and source links only as their actual files land. Root overview includes all eight groups defined in 02. Each static subgroup may be expanded into source index, not fake running machinery.

## Legacy template disposition (all 14)

The following cards, scenarios, lenses, runtime flags and law IDs are from the shipped catalog. Runtime flag `execute` means allowlisted real fixture, not a persistent running implementation. `model` means pure model, `illustrative` means declared walkthrough, `observe` means retained adapter samples. Template library and `/mechanisms/:id` preserve these. New Lab-specific models must not misrepresent current legacy semantics.

| Card | Runtime flag | Scenarios | Lenses | Laws | Atlas association |
|---|---|---|---|---|---|
| `admission` | execute | saturation, identity | graph, sequence | CAP-1, CAP-2 | core.admission, runtime.ledger, lab.pool (compatible concept; new permit semantics) |
| `genserver` | execute | saturation, identity | graph, sequence | CAP-1, CAP-2 | runtime.ledger, lab.pool/store (OTP pattern) |
| `core` | illustrative | boundary | graph, sequence | CORE-1 | core, runtime.ledger |
| `delivery` | execute | timeout, happy | graph, sequence | DEL-1, DEL-2 | core.delivery, runtime.delivery; lab.worker uses distinct attempt model |
| `task` | execute | sum | graph, sequence | TASK-1 | runtime.task-supervisor, runtime.run-worker |
| `supervisor` | execute | restart | graph, sequence | SUP-1 | app.supervisor, runtime.supervisor-fixture, lab.worker-supervisor |
| `registry` | execute | local | graph, sequence | REG-1 | runtime.registry |
| `pubsub` | execute | local | graph, sequence | PUB-1 | runtime.pubsub, observation stream |
| `journal` | observe | retention | graph, sequence | OBS-1 | observation.journal |
| `liveview` | observe | interaction | graph, sequence | LV-1 | web.legacy-session, web.session |
| `fence` | model | stale, conflict | graph, sequence | FEN-1 | core.fence; lab.store new owner/scope/persistence guards |
| `raft` | model | split | graph, sequence, quorum | RAFT-1 | core.raft only, no live Raft |
| `two-phase` | model | window, abort | graph, sequence | 2PC-1 | core.two-phase only, no live 2PC |
| `paxos` | model | adoption | graph, sequence, quorum | PAX-1 | core.paxos only, no live Paxos |

## Existing verified anchor ranges (unique path+marker)

These are baseline ranges only; generator resolves after formatting. They are useful for seed source refs, but narrow exact function/guard spans and new atlas reverse associations are required.

| Anchor | Path | Lines |
|---|---|---:|
| `admission` | `lib/tax/core/admission.ex` | 11–30 |
| `ledger` | `lib/tax/runtime/ledger.ex` | 31–50 |
| `heartbeat` | `lib/tax/runtime/ledger.ex` | 67–80 |
| `shared` | `lib/tax/runtime/experiments.ex` | 164–182 |
| `model` | `lib/tax/core/model.ex` | 25–44 |
| `session` | `lib/tax/core/session.ex` | 38–45 |
| `delivery` | `lib/tax/core/delivery.ex` | 7–25 |
| `statem` | `lib/tax/runtime/delivery.ex` | 16–27 |
| `run` | `lib/tax/runtime/experiments.ex` | 8–27 |
| `task` | `lib/tax/runtime/experiments.ex` | 43–62 |
| `application` | `lib/tax/application.ex` | 9–28 |
| `supervisor` | `lib/tax/runtime/experiments.ex` | 57–76 |
| `registry` | `lib/tax/runtime/experiments.ex` | 88–107 |
| `pubsub` | `lib/tax/runtime/experiments.ex` | 103–122 |
| `journal` | `lib/tax/runtime/journal.ex` | 25–44 |
| `observe` | `lib/tax/runtime/observe.ex` | 30–49 |
| `liveview` | `lib/tax_web/live/workbench_live.ex` | 54–73 |
| `fence` | `lib/tax/core/fence.ex` | 6–25 |
| `raft` | `lib/tax/core/raft.ex` | 7–26 |
| `two_phase` | `lib/tax/core/two_phase.ex` | 5–24 |
| `paxos` | `lib/tax/core/paxos.ex` | 13–32 |

## Tracked path inventory (131 files)

| Path | Primary atlas node/group | Seed symbol or boundary | Treatment |
|---|---|---|---|
| `.formatter.exs` | `tooling.config` | configuration / build | static; safe fields only |
| `.github/workflows/ci.yml` | `tooling.config` | configuration / build | static; safe fields only |
| `.gitignore` | `tooling.config` | configuration / build | static; safe fields only |
| `CHANGELOG.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `HANDOFF.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `LICENSE` | `tooling.documentation` | documentation / license | static supporting artifact |
| `MANIFEST.json` | `tooling.build` | inventory | static artifact |
| `README.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `assets/css/app.css` | `web.layout` | CSS layout / responsive / reduced motion | static styles |
| `assets/js/app.js` | `web.transport` | TaxWorkbench hook; LiveSocket | connection, refresh and server event dispatch |
| `assets/js/workbench.mjs` | `web.renderer` | mountWorkbench; patchMarkup; render; graph/sequence/quorum | actual client UI, source link and selection; no BEAM PID |
| `assets/tax.svg` | `web.layout` | asset | static asset |
| `config/config.exs` | `tooling.config` | configuration / build | static; safe fields only |
| `config/dev.exs` | `tooling.config` | configuration / build | static; safe fields only |
| `config/prod.exs` | `tooling.config` | configuration / build | static; safe fields only |
| `config/runtime.exs` | `tooling.config` | configuration / build | static; safe fields only |
| `config/test.exs` | `tooling.config` | configuration / build | static; safe fields only |
| `docs/design/01_requirements.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `docs/design/02_runtime_machines.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `docs/design/03_discovery.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `docs/design/04_backlog.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `docs/design/05_references.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `experiments/README.md` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/admission_inputs.json` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/formal/report.json` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/formal/spec.ex` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/foundry/canonical_fixture.json` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/foundry/projection.json` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/held_out/labels.json` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/held_out/lib/ambiguous.ex` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/held_out/lib/conditional.ex` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/held_out/lib/decoy.ex` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/held_out/lib/dynamic.ex` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/held_out/lib/queue.ex` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/held_out/lib/receiver.ex` | `tooling.experiments` | fixture / result | static experimental evidence |
| `experiments/held_out/lib/worker.ex` | `tooling.experiments` | fixture / result | static experimental evidence |
| `guides/01_start.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/02_experience.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/03_architecture.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/04_machinery_contract.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/05_evidence.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/06_laws.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/07_knowledge.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/08_implementation.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/09_operations.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/10_catalog.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `guides/11_validation.md` | `tooling.documentation` | documentation / license | static supporting artifact |
| `lib/mix/tasks/tax.catalog.ex` | `tooling.cli.catalog` | Mix task entry | static CLI; no browser shell |
| `lib/mix/tasks/tax.check.ex` | `tooling.cli.check` | Mix task entry | static CLI; no browser shell |
| `lib/mix/tasks/tax.extract.ex` | `tooling.cli.extract` | Mix task entry | static CLI; no browser shell |
| `lib/mix/tasks/tax.match.ex` | `tooling.cli.match` | Mix task entry | static CLI; no browser shell |
| `lib/mix/tasks/tax.model.ex` | `tooling.cli.model` | Mix task entry | static CLI; no browser shell |
| `lib/mix/tasks/tax.preview.ex` | `tooling.cli.preview` | Mix task entry | static CLI; no browser shell |
| `lib/mix/tasks/tax.run.ex` | `tooling.cli.run` | Mix task entry | static CLI; no browser shell |
| `lib/tax.ex` | `app` | Tax module | public project entry / static |
| `lib/tax/application.ex` | `app.supervisor` | start/2; config_change/3 | actual root and child startup, supervision |
| `lib/tax/core/admission.ex` | `core.admission` | initial / step / laws | pure kernel; no live process |
| `lib/tax/core/comparison.ex` | `core.comparison` | compare/2 | pure model/sample comparison |
| `lib/tax/core/delivery.ex` | `core.delivery` | initial / step / laws | pure kernel; no live process |
| `lib/tax/core/explorer.ex` | `core.explorer` | check/3 | finite exploration and limits |
| `lib/tax/core/fence.ex` | `core.fence` | initial / step / laws | pure kernel; no live process |
| `lib/tax/core/inputs.ex` | `core.inputs` | validate/2 | pure bounded input validation |
| `lib/tax/core/model.ex` | `core.model` | module/1; initial/1; frames/3; append_frame/5 | pure model registry, rejection and provenance |
| `lib/tax/core/paxos.ex` | `core.paxos` | initial / step / laws | pure kernel; no live process |
| `lib/tax/core/preview.ex` | `core.preview` | canonical preview export | illustrative model output |
| `lib/tax/core/projection.ex` | `core.projection` | workbench/3 | pure projection; attach atlas frame separately |
| `lib/tax/core/raft.ex` | `core.raft` | initial / step / laws | pure kernel; no live process |
| `lib/tax/core/session.ex` | `core.session` | new/1; select/2; configure/2; seek/2; current/1 | pure model cursor/input |
| `lib/tax/core/two_phase.ex` | `core.two-phase` | initial / step / laws | pure kernel; no live process |
| `lib/tax/knowledge/catalog.ex` | `knowledge.catalog` | revision/0; all/0; get/1; search/1 | static catalog/template associations |
| `lib/tax/knowledge/discovery.ex` | `knowledge.discovery` | view/1; review/2 | revision-bound candidate review |
| `lib/tax/knowledge/extractor.ex` | `knowledge.extractor` | scan/1; features/1; walk/3 | static module-local syntax evidence and diagnostics |
| `lib/tax/knowledge/matcher.ex` | `knowledge.matcher` | rule/fact matching | static candidate evidence |
| `lib/tax/runtime/delivery.ex` | `runtime.delivery` | start_link/0; command/2; snapshot/1; handle_event/4 | ephemeral statem; fixture commit evidence |
| `lib/tax/runtime/experiments.ex` | `runtime.experiments` | execute/3; pulse/1; emit_pulse/4; await_task/2; await_child/3 | actual fixture boundaries; no long-lived service |
| `lib/tax/runtime/journal.ex` | `observation.journal` | init/1; append/1; read/2; handle_call/3 | actual retention owner and epoch |
| `lib/tax/runtime/ledger.ex` | `runtime.ledger` | start_link/1; command/2; pulse/2; snapshot/1; handle_call/3; handle_info/2 | actual shared ledger and fixture owner |
| `lib/tax/runtime/local_observation.ex` | `observation.local-read` | read/4; authorized?/2 | read-only opt-in seam; no token display |
| `lib/tax/runtime/observe.ex` | `observation.observe` | boot/0; incarnation/1; emit/6; append/5 | trusted event normalization and loss/identity |
| `lib/tax/runtime/run.ex` | `runtime.run` | manifest/4; finish/6; note_observation/3; capture/1; execute/2; compare_steps/6 | actual run status and independent comparison |
| `lib/tax/runtime/run_worker.ex` | `runtime.run-worker` | start/2; watch/2; capacity_error?/1 | monitored disposable worker; task capacity |
| `lib/tax_web/components/layouts.ex` | `web.layout` | root layout | static shell source |
| `lib/tax_web/endpoint.ex` | `web.endpoint` | endpoint configuration/socket | service aggregate + source |
| `lib/tax_web/error_html.ex` | `web.errors` | error rendering | static error path |
| `lib/tax_web/live/workbench_live.ex` | `web.legacy-session` | mount/3; handle_event/3; handle_info/2; choose_session/2; refresh/1; terminate/2 | actual session aggregate + legacy actions / disposable lifecycle |
| `lib/tax_web/router.ex` | `web.router` | browser pipeline; live routes | declared route map |
| `mix.exs` | `tooling.config` | configuration / build | static; safe fields only |
| `mix.lock` | `tooling.config` | configuration / build | static; safe fields only |
| `preview/frames.json` | `core.preview` | generated preview | illustrative artifact |
| `preview/index.html` | `core.preview` | generated preview | illustrative artifact |
| `priv/catalog/discovery.json` | `knowledge.catalog` | generated bundle / schema / rules | artifact, static |
| `priv/catalog/machinery.json` | `knowledge.catalog` | generated bundle / schema / rules | artifact, static |
| `priv/catalog/rules.json` | `knowledge.catalog` | generated bundle / schema / rules | artifact, static |
| `priv/catalog/schema.json` | `knowledge.catalog` | generated bundle / schema / rules | artifact, static |
| `priv/static/assets/tax.svg` | `web.layout` | asset | static asset |
| `scripts/build_catalog.py` | `tooling.build` | generator / script entry | static tooling |
| `scripts/build_preview.py` | `tooling.build` | generator / script entry | static tooling |
| `scripts/check_cli.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_discovery.py` | `knowledge.discovery` | script entry / trusted index | static tooling |
| `scripts/check_evidence.py` | `observation.archive` | script entry / bounded archive | static tooling, no live archive service |
| `scripts/check_live.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_live_interactions.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_live_lifecycle.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_live_restart.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_preview.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_preview_parity.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_renderer.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_source.py` | `tooling.validation` | check entry | static verification |
| `scripts/check_workbench.py` | `tooling.validation` | check entry | static verification |
| `scripts/discovery.py` | `knowledge.discovery` | script entry / trusted index | static tooling |
| `scripts/evidence_store.py` | `observation.archive` | script entry / bounded archive | static tooling, no live archive service |
| `scripts/export_review.py` | `tooling.build` | generator / script entry | static tooling |
| `scripts/formal_probe.py` | `tooling.experiments` | fixture / adapter | static experimental tool; no live service claim |
| `scripts/foundry_projection.py` | `tooling.experiments` | fixture / adapter | static experimental tool; no live service claim |
| `scripts/legacy_discovery.py` | `knowledge.discovery` | script entry / trusted index | static tooling |
| `scripts/live_fixture.exs` | `tooling.experiments` | fixture / adapter | static experimental tool; no live service claim |
| `scripts/peer_fixture.exs` | `tooling.experiments` | fixture / adapter | static experimental tool; no live service claim |
| `scripts/regenerate.py` | `tooling.build` | generator / script entry | static tooling |
| `scripts/requirements-dev.txt` | `tooling.build` | generator / script entry | static tooling |
| `scripts/verify_catalog.py` | `tooling.validation` | check entry | static verification |
| `test/tax/application_acceptance_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax/catalog_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax/core_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax/extractor_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax/next_correctness_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax/preview_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax/runtime_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax/workbench_extension_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax_web/workbench_lifecycle_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/tax_web/workbench_live_test.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |
| `test/test_helper.exs` | `tooling.validation` | test module / assertions | test evidence, not running process |

## Critical boundary associations to implement (minimum)

| Edge / subject | Caller / producer | Owner / consumer / evidence | Widgets |
|---|---|---|---|
| app starts shared services | `Tax.Application.start/2` | named Supervisor actual children; config and acceptance test | UI06,38 |
| browser → legacy LiveView | `app.js` hook pushEvent | `WorkbenchLive.handle_event/3`, `publish/1`, `view/1`, `Projection.workbench/3` | UI02,21,44 |
| model frame | `Session.select/configure`, `Inputs.validate` | `Model.frames/3`, specific pure kernel, laws and Explorer | UI15,20,26 |
| actual permit | `Experiments.execute/3` or `Run.compare_steps/6` | `Ledger.command`, `handle_call`, `Admission.step`, independent snapshot | UI12,29 |
| pulse | `WorkbenchLive` pulse event, `Experiments.pulse/1` | `Ledger.pulse/2` single owner callback, `emit_pulse/4`, exact ownership regression | UI21,29 |
| actual delivery fixture | `Run.execute`, `Delivery.command` | `Delivery.handle_event`, pure Delivery.step, fixture evidence label | UI15,25 |
| task and cancellation | `WorkbenchLive.start_work/cancel_work/terminate` | `RunWorker.start/watch`, TaskSupervisor, `Run.finish`, deadline | UI21,38,44 |
| observation | `Observe.emit/6` | `Journal.handle_call` append/read, source/owner+observer identity, telemetry | UI12,24,37 |
| discovery | `scripts/discovery.py`, Mix extract | `Extractor.scan`, Matcher, Discovery.review, fact excerpts | UI18,39 |
| source navigation | source generator, current Git location sidecar (new) | verified anchor, SourceLinks, renderer | UI01,17,18 |
| lab command | AtlasLive/gateway (new) | Controller capability guard, actual owner, independent probe/command event | UI35,45 |
| lab authority/commit | Controller activation / Channel request (new) | StoreLogic exact scope/epoch/owner, file ack, Store event + independent snapshot | UI12,26,31 |
| lab lifecycle | worker supervisor/monitor (new) | Pool release exact attempt, new incarnation, controller gate | UI14,29,38 |
| lab replay | capture baseline/prefix (new) | reducer only to selected position, inspector/metric/law | UI22–28,37 |

Review all new graph node/edge/source mappings in W1–W6; do not treat this table as proof of current live bindings. At release each primary surface must have identity, structure, behavior, communication, resources, correctness, evidence, implementation and controls disposition: supported with actual adapter, declared/static with reason, or inapplicable. Explicitly track gaps; no requirement to instrument every function or OTP internal process. All first-party paths accounted for, important mechanisms and boundaries mapped to exact verified source, and widget coverage tested as specified in 05/12.
