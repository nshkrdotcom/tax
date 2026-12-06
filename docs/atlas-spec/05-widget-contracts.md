# 05 — Widget buildout and binding contracts

A widget is complete when it renders real or explicitly declared data, has loading/empty/stale/unavailable/disabled states, handles selection and error, links to source, and is tested. The renderer never calculates a new runtime fact from animation, command intent or model expectation. Data binding path names below refer to the atlas frame in [08](08-data-and-transport-contracts.md); `D` = descriptor, `F` = selected frame, `V` = view context. `D`-only widgets are valid in disconnected/source-only mode. All F-driven widgets show sample/observation age and scope on selection. Null is unavailable, not zero. Use semantic IDs as DOM keys. Status badges: declared (gray dotted), observed (solid + label), modeled (diamond), illustrative (outline), stale (clock), unknown/gap (hatched/?), rejected (cross + reason). Law and process status separate.

## Complete inventory

| Widget ID | Placement | Data and renderer | Interaction and non-success state |
|---|---|---|---|
| UI01 Project/revision header | all | D.project, source metadata, F.context | GitHub repo, copy commit, dirty/stale warning; missing remote shows local only |
| UI02 Mode/transport badge | all | V.mode, F.provenance, stream freshness | Live/Replay/Fixture/Model clear, reconnect refresh, no auto-substitution |
| UI03 Search/command palette (navigation only) | all | D nodes/edges/templates/sources/symbols | filter, keyboard results; no mutation command execution; empty result |
| UI04 Breadcrumb/history | all | V.route, D.parents | up/back/lateral restoration; invalid history unavailable |
| UI05 Navigation tree/list | all | D containment, search, selected IDs | expand/collapse, keyboard, cross-links, static filter |
| UI06 VM health/count strip | overview | F.aggregates.vm + mapped physical count | drill into source/sample; unavailable metrics not zero |
| UI07 Group overview tile | overview | D.group, F.aggregates group | open/select, declared child count vs observed coverage, stale |
| UI08 Typed graph canvas | 0/1/2 | D.layout/ports/edges + F.edge_activity/instances | select, Enter, pan/zoom/fit, graph/list alternative; declared edges remain static |
| UI09 Lens/filter toolbar | graph | V.lens, D kinds, quality | architecture/supervision/communication/resources/authority/source; maintain selection |
| UI10 Instance micro-instrument | circuit | D.role/physical, F.instances | actual phase/status/2 primary fields/age, open/source; absent process differs from unknown |
| UI11 Alias/group bracket | circuit | D.atomic_groups, physical mapping | show same physical identity; count/history once; select alias or owner |
| UI12 Port/edge activity | graph | D.edge, F.edge_activity references | spotlight; distinguish sent/received/held/forwarded/commit/reply/suppressed; no implied delivery |
| UI13 Boundary spotlight | circuit/interior | selected edge + both observed subjects + evidence | compare timestamps, source both sides; unknown parent dashed stub; Esc restore |
| UI14 Instance identity/lifecycle | interior | F physical/incarnation/status/child metadata | follow replacement vs pin history; source; no raw PID control |
| UI15 State machine | interior | D transition/guard refs, F.phase and event | select guard/transition; no active state without observation; pure model explicitly model |
| UI16 State field table/diff | inspector | F.instance fields and prior comparable observation | show units/source; changed only across same run/incarnation/field, unavailable before/after |
| UI17 Source excerpt/gutter | all detail | D source range/hash/excerpt and ref status | open GitHub exact, copy, reverse lookup; uncommitted/stale local excerpt label |
| UI18 Source index/backlinks | source page | D sources/reverse index, AST candidate refs | filter path/symbol, select role/edge/widget; no automatic promotion |
| UI19 Template library | templates | existing catalog cards/modes/lenses | open legacy workbench, actual realization links; model-only badge |
| UI20 Model controls and laws | legacy/core | existing Session/Model/Inputs/Explorer | configure/seek/check, explicit rejection; never command in model |
| UI21 Real fixture run/manifest | legacy/runtime | existing WorkbenchLive/Run/Journal | Run/Cancel/Pulse/Sample/export with existing lifecycle; no shared lab reset |
| UI22 Timeline swimlanes | lab/live or replay | F capture prefix/head, D lanes, explicit parents/correlation | seek exact event, collapse lane/group, drag with frozen IDs; no future evidence |
| UI23 Timeline cursor transport | lab | V.cursor, F head/retained | first/prev/next/last/follow/replay play/pause; seek unavailable after cap; Return Live |
| UI24 Event accessible table | observation/lab | same prefix and selected event | sort/filter display only, cursor by stable ID; missing parent text |
| UI25 Evidence split inspector | detail | F evidence, matching scope keys and samples | local belief vs independent result, assumptions/unknowns; no causal guess |
| UI26 Law/guard panel | detail | D laws/guard source, F scoped result | show method, assumption, evidence refs and not-evaluated; open bounded model where supported |
| UI27 Resource strip | overview/circuit | F.metrics physical ID + incarnation, units/cap | drill metric; exact units, unknown values, dedup alias |
| UI28 Metric sparkline/detail | interior | actual timestamped F.metric samples | select sample, gaps break line, rate only same incarnation; no interpolation |
| UI29 Permit/capacity widget | Pool/Ledger | F held identities/capacity, D guard | resize only lab Pool; select attempt; rejection below held, unknown cap/held |
| UI30 Queue/job/attempt table | Controller | F bounded pending/active/terminal records | submit/surge, inspect job, attempts; accepted queue != durable; visible limits |
| UI31 Authority/effect table | Store | F scope/epoch/owner/key hash/result/count/version | select scope, transfer/dispatch/reconcile/restart via appropriate capabilities; no pretend lease |
| UI32 Channel envelope table | Channel | F pending/held/outcome/IDs + rule metadata | hold/release/drop-next controls; distinguish installed rule vs applied fault |
| UI33 Worker controls | Worker A/B | F current phase/incarnation/capability preconditions | pause/resume/crash/dispatch/reconcile/retry; confirm destructive crash, pending state |
| UI34 Scenario controller | Lab | D scenario IDs, F script step, independent barrier status | run/cancel, progress, failure reason; no overlapping script |
| UI35 Command form/status history | live | D typed capabilities + F commands | validate, submit, accept/observe/reject/unknown, no automatic resend; disabled reason |
| UI36 Reset/profile dialog | Lab | F run/profile/readiness, D options | explicit confirmation old capture discarded, export first, reset baseline; disable duplicate |
| UI37 Capture/quality strip | lab/observation | F quality watermark/epoch/gap/cap/dropped count | inspect gap, export, refresh; lost pin unavailable not nearest event |
| UI38 Supervision tree | overview/runtime/lab | D declared groups + F actual children/monitor lifecycle | select child or actual DOWN/restart event; static/actual separate |
| UI39 Discovery candidate review | knowledge/legacy | existing Discovery.view + source links | matched/missing/contradictions/unresolved, review note session-local, stale reject |
| UI40 Coverage inspector | all/coverage page | D coverage + F available adapters | explain supported/partial/N/A, link owner and evidence; no misleading percent |
| UI41 Export capture | Lab | server current capture and context | download explicit bounded JSON; no disk path input; cap/gap explicit; disabled unavailable |
| UI42 Empty/error/reconnect banner | all | F quality, V transport, error codes | retry read-only refresh, return live, back; no fixture substitution or automatic command resend |
| UI43 Config/build/tooling panel | tooling | D static manifest, actual generated revisions | source link, copy CLI snippets; no shell execution or secrets |
| UI44 Session/ephemeral list | web/runtime | F aggregate and bounded actual entries | select current session/run; truncated count, privacy-safe IDs; no arbitrary process controls |
| UI45 Active script/barrier evidence | lab | F script expected vs actual independent checks | inspect barrier source/event, cancel future steps; not automatic rollback |

## Binding and rendering details

Timeline x-axis accepted capture position, not wall-clock; y-lanes Controller, Pool, Authority, Worker A, Worker B, Channel, Sink with Store alias bracket and lifecycle lane. Equal spacing acceptable; show timestamp/local sequence in tooltip. Actual arrow only explicit parent or correlated send/receive accepted refs. Commit diamond, activation/restart divider, suppression X, timeout `?`, gaps hatched. At low zoom group chips and display count (expand to actual records); no interpolated events. Replay range and keyboard map immutable event IDs, drag freezes index mapping; update live head without moving pinned cursor. Accessible table exposes all retained fields. Metrics sparkline uses timestamp and units, same incarnation only for deltas; gap break, stale marker, no rate from missing data.

Tile anatomy: title and role, phase/runtime status, one or two important fields and age, port names, source and enter buttons. Use status color only in accent, not fill entire graph; selected outline independent of phase. Unknowns are hatched/text; no graph flicker on each sample. Cross-highlight graph edge, event, source and inspector on selection. UI35 command lifecycle list shows request, accepted, observed domain outcome or rejected/unknown, current precondition and actual evidence; command result may be 'observed rejection' as legitimate lab experiment. Form validation server authoritative; visible error and retained input. Pending controls block only conflicting actions, never lock navigation. Destructive local lab actions confirm exact target/run/incarnation. Read-only self and historical contexts display disabled reason rather than fake action.

## Required primary widgets by surface

Every surface: UI01–05, UI17, UI40, UI42. Overview UI06–09, UI27, UI38. Each circuit UI08–14 as applicable, UI25–28, UI37. Web UI44, actual route/state details; Core UI15/16/19/20; Knowledge UI18/19/39; Runtime UI21/29/38/44; Observation UI22–25/37/28 (live retention only outside Lab); Lab UI22–38/41/45; Tooling UI18/43. Role-specific interiors: Pool UI29; Store UI31; Channel UI32; Workers UI15/33; Controller UI30/34–36/45; WorkerSup UI38. Unsupported measurements are explicit, pure/static roles never render pretend process metrics. Acceptance inspect each widget against actual frame adapter or declared data, test unavailable and reconnect, keyboard, selection and source. Add fixture cases for stale, gap, reset, alias, rejected command, suspended worker, unavailable probe, invalid source and disconnect; final live tests required for real behavior.
