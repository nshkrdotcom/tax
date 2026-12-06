# 04 — Pages, visual hierarchy and interaction design

## Common shell

Use restrained existing Tax styling: dark-neutral canvas, high contrast text, thin circuit traces, state badges with text/icon (never color alone), monospace IDs and code. Each page has a persistent project/ref strip, mode/provenance, connection/age, global search, breadcrumbs, view lens, inspector, and where appropriate timeline. Header clearly says `LIVE`, `REPLAY · OBSERVED`, `MODEL`, or `ILLUSTRATIVE FIXTURE`. Display live availability separately from topology. A source-only page can remain useful when disconnected. On reconnect disable mutations until current context is known. A hidden or unsupported control must have a reason in capabilities inspector; no dead tabs or decorative fake controls.

## P0 — Whole-system overview `/`

Default at desktop (1440×900 design target, not required fixed dimensions):

```text
+ TAX / atlas   origin: nshkrdotcom/tax @ 0766493   LIVE ●  sample 0.3s  Search [ / ] +
| VM: beam-… | mapped roles  ... | observed physical ... | unavailable ... | run status |
+ Explore --------+ Architecture  Supervision  Resources  Source coverage + Inspector ---+
| System          | [ Browser / Web ]------ intent ------[ Runtime ]     | Tax.Runtime   |
| > Web           |      | frame                            | effects    | Ledger        |
| > Knowledge     | [ Knowledge ] -> [ Pure Core ] -> [ Projection ]      | role: owner   |
| > Core          |      | source               ^           |             | incarnation… |
| > Runtime       | [ Tooling / CLI ]       [ Observe / Journal ]        | held / cap …  |
| > Observation   |                               ^      |               | last sample…  |
| > Lab           | [ Lab: Controller, pool, workers, channel, Store ]    | [Open circuit]|
| > Tooling       |      declared containment / observation links        | [Source]      |
| Templates       |    Fit  -  +  Center selected  [graph/list]           | why unknown?  |
+-----------------+------------------------------------------------------+---------------+
| recent actual events / quality notices | sampler status | active run & commands summary |
+-----------------------------------------------------------------------------------------+
```

Whole VM aggregate process count, total memory and uptime if safe measured; separately show mapped role count and unique observed physical count (aliases excluded), missing/stale count and coverage. Group cards show runtime availability, actual metric or `—`, child roles, count of static items, and last observed event when known. Clicking group selects preview; Enter or Open opens circuit. Click edge enters Spotlight. Toggle supervision shows actual top-level children and known statuses, not guessed parentage. Resource lens shows pressure by unit/capacity, not incomparable sum across all kinds. Source coverage lens shows mapped/static/partial status, not test coverage percent. Recent event feed displays retained scope and observation origin. Run quick link navigates to Lab; no reset on overview navigation. VM overview is live only initially; if entered from Lab replay, show static overview and replay-scoped lab summary plus `other runtime state unavailable at this cursor`.

## P1 — Subsystem circuit `/atlas/:subsystem`

### Lab circuit

```text
+ System > Fenced-work lab               LIVE  run R  volatile / synced-file  [Return live] +
| [Scenario ▼] [Run] [Cancel script]  [Submit] [Surge] [Reset…]   command status             |
+ Map/nav ---+----------------------- circuit ----------------------------+ Evidence ------+
| Controller | [Controller / pending queue 0/8]                          | Selected edge  |
| Pool       |     | admit        | activate                              | request m17    |
| Worker A   | [Pool: held/cap]   |          +-- Store physical bracket --+ delivered?     |
| Worker B   |    |     |         +--------->| Authority: scope/epoch     | guard / result |
| Channel    | [A: phase] [B: phase]         | Sink: effects, dedup       | Source refs    |
| Store      |    | req    | req             +---------------------------+| local belief   |
| WorkerSup  |    +-----[Channel: held 0/8]------- write / reply ----------| actual evidence|
|            |         explicit reply paths, lifecycle bracket over A/B    | allowed action |
+------------+-----------------------------------------------------------+----------------+
| resources: held/cap | queue | mailbox A/B | store memory | hold count | capture watermark |
| Timeline  [Live head +N] [|<] [<] [Play] [>] [>|] [cursor=============] [Table]            |
| Controller   ◇ submit       ◆ activate B                                                   |
| Pool            ◆ acquire                                ◆ release                        |
| A                 send -------- ? timeout                       reconcile                |
| B                                  send ------ result                                    |
| Channel                forward  X suppressed                                             |
| Sink                        ◆ commit          reuse                                        |
+-----------------------------------------------------------------------------------------+
```

The mockup is geometry and example labels only; no hardcoded live numbers. Actual cards show title, logical role, physical alias, phase/runtime badge, two primary values, age/quality, enter/inspect action, ports. Reserve 12–16px between cards and connector labels; use 24px minimum edge hit areas, 44px touch actions, consistent arrow directions. Distinct orthogonal lanes for command/admission, authority/write, reply/knowledge, and observation/lifecycle. Supervisory bracket is not a message. Store bracket must make co-location explicit; no fictitious network edge between Authority and Sink. Highlight selected actual edge with pulse only for accepted evidence, motion off for reduced motion. Keep static positions independent of count changes. The inspector shows selected role or edge, evidence/guard/implementation/action tabs as applicable. Source links at every card header and selected boundary. Lens switch keeps same selected entity and cursor.

### Other circuits

| Circuit | Composition and specific widgets |
|---|---|
| Web | Browser → Endpoint → Router → LiveView → Session/Projection → hook → DOM; actual session count, event/response categories, connection and refresh; inspect route, renderer, session sample; external browser not BEAM PID |
| Core | Inputs → Session → Model registry → pure kernel → frame/law → Explorer/Comparison/Projection/Preview; deterministic models and law panels link to template; `pure/code only` label, no fake memory/mailbox |
| Knowledge | Curated atlas/catalog, source index, extractor → facts → matcher → candidates → review → catalog link; revision, diagnostics, matched/missing facts and candidate reviewer; no automatic promotion |
| Runtime | Supervisor/Registry/PubSub/TaskSupervisor, RunWorker → Experiment → isolated Ledger/Delivery or fixture services; shared Ledger separately; active disposable runs, held/cap, task occupancy, source and legacy control link |
| Observation | Producers → Observe → Journal → capture/stream/sampler → Projection; counters, head/retention/epoch, sample budget, gap strip, event inspector, LocalObservation policy; no recursive observation traffic |
| Tooling | Mix tasks and generator pipeline, configuration, tests and experimental adapters; static dependency/source navigation, local command snippets not clickable shell execution, build artifacts and revision |

Every circuit supports graph/list alternative, boundary spotlight, inspector and source jump. If it is code-only, timeline shows actual model frames only in model lens or `No live event adapter; declared flow` instead of empty pretend history. In Self live mode relevant events are bounded recent observations; do not imply composite replay of self before implemented.

## P2 — Instance interior `/atlas/:subsystem/:node`

```text
+ System > Lab > Worker A   incarnation A2 (current)  state awaiting_reply  [Back] +
| Neighbors     | state machine (declared)                | Instance inspector    |
| Pool          | idle -> admitted -> granted -> awaiting| ID, owner, attempt    |
| Authority     |                 unknown <- timeout     | token scope / epoch   |
| Channel       |                   | reconcile          | local state & sample  |
| Sink          | done / rejected <- matching evidence   | source + guard        |
| Template      | [current evidence ring on actual phase]| [Pause] [Resume]      |
|               | guard table and last transition        | [Reconcile] [Crash…]  |
|               | mailbox / memory / reductions         | allowed / denied why  |
+---------------+-----------------------------------------+-----------------------+
| same timeline / cursor / selected event                                             |
```

Actual state machine comes from curated description and observed post-state, not animation inference. A pure node interior instead shows inputs, function flow, outputs, invariants and model link; a service aggregate shows child list and bounded selected child inspector. For each phase display definition, entering event, guard, possible next transitions, current evidence, source. Use distinct `runtime suspended` and `protocol phase`; sample is not a transition. Store interior shows authority table and effect/dedup records and atomic group, persistence/version, exact rejection reason; Pool interior permit list and owner incarnation; Channel interior held/pending/dropped messages and correlation; Controller queue, script step/barrier and status; WorkerSup actual children, replacement/incarnation timeline. Each can traverse neighbors via ports and backlinks. For shared Ledger show admission and GenServer as two lenses of the same owner, link `Ledger.command`, `pulse`, heartbeat and core model separately. Do not automatically start lab from an interior.

## P3 — Detail sheet and boundary spotlight

```text
Worker A / local belief                Store / independent sampled evidence
attempt a1, epoch 1, unknown           scope j1, active epoch 2, owner B
          request m1 ----> Channel ----> exact-epoch guard
                                            stale_authority (observed)
Evidence: accepted record E…, owner probe t…, missing parent? …
Known / Unknown / Assumptions | State diff | Law | Source: file:Lx-Ly [GitHub]
Allowed: reconcile (live only) | no claim that timeout alone implies drop or rejection
```

Inspector tabs: Summary (identity/role/relationships); State (typed fields, sample age, diff from comparable prior sample); Communication (message/edge/correlation/outcome); Evidence (observer, local belief, independent observation, scope and unknowns); Resources (metric history); Laws (formula, method, result, limits); Source (exact code, backlinks, GitHub); Controls (typed controls/status). Show only applicable tabs with meaningful content, plus coverage notes explaining inapplicable. A source sheet can open from event/transition/guard or law without leaving timeline; clicking event focuses exact position and edge, clicking a field shows source/meaning. Click edge selects both ends with timestamps; click source goes to source index with `return to <node/event>` link. Source URL opens new tab with safe rel; in-app backlink retains selection.

## P4 — Source atlas and template library

```text
+ Source atlas   ref @ SHA  [search path / symbol / anchor]  status: clean / stale +
| paths & symbols             | exact excerpt / line gutter | implemented by / maps to |
| lib/tax/runtime/ledger.ex   | 31 def handle_call ...      | runtime.ledger          |
|  Ledger.handle_call/3       | …                          | template.admission      |
|  Ledger.pulse/2             | [Copy permalink] [GitHub]   | event: permit acquired  |
| ...                         | sha256, source revision    | edge: command -> ledger |
+-----------------------------+----------------------------+-------------------------+
```

Reverse lookup by file or indexed symbol returns all curated roles/edges/guards/widgets/controls/laws and static discovery candidates separately. Select candidate to open existing Discovery inspector and exact matched facts. Candidate evidence never asserts actual implementation automatically. Source-only files mapped to tooling/knowledge/core remain navigable. Library lists all 14 original templates, model/real fixture/observe badges, assumptions, realization links and unchanged legacy route. `actual realizations` shows mapped instances only; model-only protocols have pure source, no runtime instance. Coverage page lists missing/partial/static-only mappings and reason, with search/filter and link to owning node; no fake 100% runtime coverage metric.

## Interaction and accessibility

At >=1280px use three columns and bottom timeline; 768–1279 collapsible nav/docked inspector; at 390px/200% zoom stack header, explicit mode and Return Live, bounded pannable canvas, readable selected tile, inspector below, compact event list expand timeline. No horizontal document overflow. Fixed lane labels with horizontal timeline scroll; keyboard and accessible event table alternative. Optical Fit/+/-/center selected controls; Enter/open semantic zoom, arrow keys move cursor only in timeline, Esc closes layers, visible focus. Avoid wheel capture outside canvas; no focus trap outside modal; touch Open button for double-click path. Motion optional, no autoplay on reduced motion. Announce command status/gaps/reconnect politely, not every sample. Contrast and shapes/text support color-blind reading. Source links meaningful, disable inaccessible actions via actual disabled state and explanation.

Review fixture desktop 1440, tablet 1024, phone 390 and 200% zoom before runtime wiring; actual browser repeat after integration. Use stable keyed DOM, no wholesale rerender on tick; preserve form drafts, source tab, camera, scroll, selected row, focus and native range drag mapping. Validate screenshot and interaction, not mere presence of widgets.
