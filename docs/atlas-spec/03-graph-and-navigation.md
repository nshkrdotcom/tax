# 03 — Graph and navigation contract

## One graph, multiple projections

The atlas graph is a curated, directed, typed multigraph; layout is a projection of that graph, not a separate tree of pages. Give every meaningful thing a stable node ID, including code-only nodes, physical runtime roles, external actors, groups and templates. Separate logical nodes, physical resources and source records. Model cards are templates: a `realizes` edge associates an actual role with a template where appropriate, but the template is not an occurrence. A source symbol may implement many roles and a role may have several source anchors. Group membership is acyclic; relationship edges can cycle. A graph edge is never inferred from a sample or visual adjacency.

```text
app overview
  +-- web ---- commands ----> lab.controller
  |     |                         |
  |     +-- projects <--- observation.journal
  +-- runtime.ledger -- realizes --> template.admission
  |     +-- implements --> source:ledger.handle_call
  +-- core.admission -- implements --> source:admission.step
  +-- lab.pool ---- permits ----> lab.worker-a
        lab.worker-a -- requests --> lab.channel -- writes --> lab.sink
        lab.authority == same physical Store == lab.sink
  +-- knowledge / tooling (code-only links)
```

### Node records

Required `id`, `kind` (`subsystem`, `role`, `library`, `artifact`, `external`, `template`, `group`), `title`, `summary`, `subsystem_id`, `parent_id` (null only for root), `source_refs`, `template_refs`, `ports`, `layout`, `capabilities`, `coverage`, `physical_id` (nullable), `runtime_kind` (`process`, `service`, `aggregate`, `ephemeral`, `none`), `detail_widgets`. Role aliases reference same `physical_id`; physical descriptors define resolution and metric ownership. A code-only node has `runtime_kind: none` and no commands. Groups are semantic containment, supervisor ownership is independently represented. Use fixed IDs (`web.session`, `runtime.ledger`, `observation.journal`, `lab.worker-a`, `lab.store`, `lab.authority`, `lab.sink`, `core.raft`). Use `template.<legacy-id>` for cards. Do not use PID, line number, file hash, or display name as logical node identity. New generated source IDs use explicit curated ID and symbol, not range.

Physical instances: server resolves static physical ID to zero/one process or a bounded aggregate. Dynamic children use a typed key (`web.session:<opaque>`, `runtime.run:<run_id>`), separate `logical_id`, physical instance ID and incarnation. IDs do not contain raw PID or arbitrary browser input. Map at most 32 active ephemeral entries per group, show total/count and omitted reason; an aggregate is not a fake process. Retired entries are historical only. No automatic process-to-role classification.

### Edge records

`id`, `from {node,port}`, `to {node,port}`, `kind`, `label`, `source_refs`, `observable_events`, `coverage`, `route_hint`, `boundary_notes`. Kinds: `contains`, `supervises`, `calls`, `messages`, `authority`, `writes`, `publishes`, `observes`, `reads`, `dependency`, `implements`, `realizes`, `related`, `same_physical`. Containment and alias relationships are non-message links; do not animate them. Only observed message/command records referencing declared edge IDs can animate boundary activity; if mapping is unknown show event in unassigned lane, no invented edge. Edges have correct direction: caller -> callee for call, producer -> receiver for message; explicit reply edge if observed separately. Distinguish send attempt vs receiver delivery vs result. Each edge maps to source on both sides where available and shows scope, sync/async, payload summary (safe), guard/failure conditions and evidence coverage. Multiple edges between nodes use separate ports/lanes. In collapsed overview aggregate underlying edge IDs by kind and direction, with counts of declared edges; don't aggregate causal order or claim observed traffic when only some members observed.

## Four scales and lenses

| Scale | Content and drill behavior | Persistent context |
|---|---|---|
| 0 System | Whole app overview with app, web, core, knowledge, runtime, observation, lab, tooling; live counts/status; select group for preview; Enter opens circuit | Live/replay/source mode, global search, VM/run/quality |
| 1 Circuit | Selected subsystem with role tiles, groups, typed ports, neighbors on boundary, active edge overlays, resource strip and timeline | Selected node/edge, run/epoch, cursor, per-subsystem camera |
| 2 Interior | One role's actual state machine or implementation flow, source and state, neighbors, selected incarnation, metrics and controls | Same cursor, evidence, links to related roles and template |
| 3 Detail | Docked inspector/detail sheet for exact event, field, transition, guard, source, metric, command or law | Underlying graph and cursor remain visible, no navigation reset |

Boundary Spotlight at scale 1 or 2 focuses source+edge+destination (or atomic group) without a fifth scale: dim unrelated paths, expand port and event chips, show both sides' local state and evidence, source refs and distinct times. Selecting a link drills only on explicit Enter/Open; simple click selects, double-click optional. Optical zoom/pan is not semantic zoom. Up/Esc restores prior camera and selection; Esc precedence dialog -> sheet -> spotlight -> parent. Cross-boundary links open destination, highlight reverse edge and retain origin breadcrumb/history. Show a list/tree alternative to every graph.

Lenses are switches over the same graph and InspectionFrame: architecture/dataflow; actual supervision/lifecycle; communication/causal; resource pressure; authority/knowledge; source coverage. They change edge visibility/color/labels, never invent additional runtime facts. Failure propagation lens shows explicitly observed DOWN/restart/dependent failure, dashed *possible dependency impact* only, no inferred cascading outage. All lenses share stable selection and cursor.

## Route contract and browser behavior

Proposed `TaxWeb.AtlasLive` separate live session from legacy WorkbenchLive. Root `/` and `/atlas` show scale 0. `/atlas/:subsystem` scale 1; `/atlas/:subsystem/:node` scale 2 (validated ID); query `focus=edge:<id>|event:<id>|source:<id>|law:<id>`, `lens=architecture|supervision|communication|resources|authority|source`, `mode=live|replay|fixture`, `run=<opaque>`, `epoch=<opaque>`, `pos=<integer>`, `inc=<opaque>`. Encode values via router helpers, bound size and whitelist IDs. Scale 3 represented by focus query rather than new page. `/atlas/sources` source index (route before dynamic subsystem), `/atlas/sources/:source_id` exact source and backlinks, `/atlas/templates` catalog index; legacy `/mechanisms/:id` unchanged. Root brand links back to atlas. Legacy card has explicit 'Back to atlas' and 'Actual realizations' links. `/atlas/coverage` static graph mapping/coverage view. Link to route only, not a PID. Invalid ID shows not-found with path to map, not fallback to unrelated admission card. Invalid or retired run/epoch/position shows historical unavailable and explicit Return to Live, no silent remap.

`ViewContext`: mode, route, lens, node, focus, pinned cursor (run+epoch+event/position), selection incarnation policy (`follow_current` vs `pinned`), camera per subsystem, panel tabs, history and search. Server validates route/mode/cursor and emits effective context; camera and cosmetic selection remain local. `RunContext` is controller-owned: VM, run, profile, readiness, physical identity map, script state, active capture. Never start/reset/cancel Lab on `handle_params`, navigation, page reload, mode change or disconnect. Navigating away from legacy card still cancels disposable experiment as before. Browser back/forward restores view, not side effects; URL stores semantic IDs and cursor, not mutable state. Local/session preferences can preserve cameras and collapsed groups; never persist command requests or resend them.

Default live follow updates cursor only when following head. Selecting historical event pins replay; updates still increment `LIVE HEAD +N`. All linked widgets consume the selected frame and same identity. A selection remains stable when filtering/lens changes (show hidden marker or clear focus explicitly). New incarnation changes live selection label to replacement; pinned replay remains old. Reset shows previous capture unavailable; explicit return resolves current context. Reconnect obtains fresh stream+run+descriptor before enabling actions. Cross-route link from replay retains compatible context; if no historical source for another subsystem show static topology with unavailable historical values (no current live leak).

## Graph validation and deterministic layout

Manual author graph groups and routes in a curated manifest, generate a versioned `priv/catalog/atlas.json`. Validate unique nodes/ports/edges, one parent, acyclic containment, reciprocal source and alias references, physical adapter registration, template ID existence, widget capability IDs, edge endpoints, non-overlapping primary layout boxes, reachable nodes and source links, no command on static/readonly node. All primary surfaces reachable in at most two selections from circuit; no orphan UI. Use canonical sorted keys and deterministic node/edge order. Preserve authored layout independent of changing measurements, reserve text overflow space; SVG viewBox + scroll/pan container. Edge routing fixed per layout with orthogonal segments, port spacing and explicit bends; do not require force layout or npm graph engine. At high level collapse details by authored group, do not shrink to illegible text. See [04](04-pages-and-interactions.md) and [05](05-widget-contracts.md).
