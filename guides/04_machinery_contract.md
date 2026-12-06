# Machinery contract and visual protocol

## Why an intermediate representation

A hard-coded diagram encodes five things at once: the mechanism's semantics, an instance, a scenario, a layout, and a view's current state. That entanglement makes reuse expensive. Tax separates them. A future codebase recognizer returns a candidate mechanism instance with source evidence; the projection compiler selects an appropriate lens; the view consumes the same data it does today.

The spike uses one immutable JSON bundle (`priv/catalog/machinery.json`) built by `scripts/build_catalog.py`. The builder is the editable curated definition plus build-time source-anchor resolver. Python is a development utility, not a runtime dependency. The bundle has `schema_version`, project, revision and mechanism cards. The same data is compiled into `Tax.Knowledge.Catalog`. A card is a curated template/realization pair for this first project; the template and instance become separate records in v2.

## v1 descriptor

```json
{
  "id": "admission",
  "title": "Bounded admission",
  "family": "Distributed primitives",
  "description": "Local state owner and a pure capacity transition",
  "version": "1.0.0",
  "provenance": "curated",
  "lens": "State machine",
  "runtime": "execute",
  "initial": "ready",
  "nodes": ["structured node records"],
  "edges": ["structured edge records"],
  "scenarios": ["structured scenario records"],
  "laws": ["structured law records"],
  "sources": ["structured exact source excerpts"],
  "assumptions": ["one local owner"],
  "tags": ["capacity", "admission"],
  "related": ["genserver", "core"]
}
```

| Record | Required fields | Meaning |
|---|---|---|
| Node | `id,title,subtitle,x,y,observation,known,unknown,action,tone` | Stable local identity, semantic explanation and independent layout hints. Coordinates are presentation only. |
| Edge | `id,source,target,label,kind` | Declared relation; not a runtime observation. `transition` and `ownership` supported. |
| Scenario | `id,title,description,actions` | Finite curated sequence. Executable models receive typed-by-convention command maps; illustrative cards receive node/label pairs. |
| Law | `id,title,formula,assumptions,derivation,scope` | Mathematical or engineering statement with premises and status envelope. Only registered executable predicates receive per-frame booleans. |
| Source | `id,path,start,end,sha256,excerpt,url,revision` | Exact bundled excerpt, hash of file bytes, line range, proposed GitHub branch. `url` is not an established live link. |

The `preview_node` and `preview_label` keys are historical descriptor hints, not the execution mapping. `Tax.Core.Preview` exports `Model.frames/2` directly, retaining authored walkthroughs and reducer values/labels/errors while stripping law verdicts and causal parents and marking every frame illustrative. The standalone builder requires the revision-matched export. The source bundle holds no credentials or user payloads.

## Graph semantics and layout

Graph node IDs are unique within the mechanism; edge endpoints must exist. `initial` and every scenario frame's node are valid IDs or an explicit nil error. The renderer maps `node` to an active glyph and independently keeps `inspected`. It animates a declared edge only when the modeled previous/current IDs correspond to an edge. A repeated node, unmodeled relation, or outcome classification not represented by a declared edge has no animation. Not all graph nodes are complete machine states; admission nodes classify outcome/guard boundaries. The label `retry*` is shorthand for a fresh acquire after a release, not an unguarded state transition. A graph is explanatory, not a formal state-space enumerator.

All real observations only highlight an explicitly emitted node ID. Arrival sequence does not create causal edges. The graph is shared across model, run and observe; the provenance and meaning of the cursor differ.

The SVG renderer uses normalized coordinate hints, rectangle endpoint clipping, curved reverse edges, typed styles, independent cursor/inspection classes and a scroll/zoom surface. New graph types initially fit this generic lens. Add richer renderers through a versioned `projection.kind` registry and layout adapter when the need is demonstrated. Use a deterministic layout engine such as ELK.js for larger generated graphs; allow explicit layout constraints and user-position overrides as presentation data. Do not encode correctness in x/y coordinates.

## Frame and observation payload

A modeled frame is a normalized value:

```json
{
  "node": "denied",
  "label": "Capacity reached",
  "state": {"capacity": 2, "held": ["A", "B"]},
  "laws": {"CAP-1": true, "CAP-2": true},
  "provenance": "modeled"
}
```

An illustrative frame has `provenance: illustrative`, no computed laws and possibly no state. A real event has a different shape (`seq`, `event_id`, `journal_epoch`, `run_id`, `mechanism`, `node`, `label`, `fields`, `observed_at_ms`, `provenance`, `observer`, `causal_parents`, `revision`, `descriptor_version`, `source_anchor`, `source`). It cannot be substituted for a modeled frame. The view payload uses `mode` plus `session` and `observation` to choose a cursor. See [evidence](05_evidence.md).

## Stable identity model for v2

```mermaid
erDiagram
  PROJECT ||--o{ REVISION : has
  REVISION ||--o{ INSTANCE : contains
  TEMPLATE ||--o{ INSTANCE : instantiates
  INSTANCE ||--o{ ANCHOR : realized_by
  INSTANCE ||--o{ LAW_BINDING : requires
  LAW ||--o{ LAW_BINDING : instantiates
  INSTANCE ||--o{ RUN : exercised_by
  RUN ||--o{ EVENT : contains
  LAW_BINDING ||--o{ EVIDENCE : checked_by
  INSTANCE ||--o{ PROJECTION : represented_by
```

Template: semantic identity/version, role slots, ports, owned state, actions, laws and failure assumptions. Instance: project/revision, parameter bindings, code anchors, implementation roles, confidence and candidate alternatives. Law binding: scoped claim, assumptions, verification method and dependencies. Projection: kind, nodes, typed relations, groups, inspector, referenced instance/law/source/event IDs and layout. Run: model/command/observation identity, revision, model versions, seed/schedule and bounds. Evidence: result, scope, observation method and gaps.

Keep logical mechanism identity independent of physical realization identity. A fenced write can be a logical collection of checks inside one physical database transaction. Represent atomic groups and typed authority scopes, not simply edges. That distinction comes directly from the supplied Foundry design notes. Tax v1 has no general binding or composition compiler; it is a vertical proof of the projection and evidence contracts.

## Evolution policy

Additive fields are ignored by old consumers only if semantics are unchanged. New required fields, changed node identity, law interpretation or event correlation require a major contract revision. A code change invalidates relevant source excerpts and may invalidate prior law evidence; preserve old run records by revision rather than relabeling them as current. The spike hashes exact source files but uses a fixed curated revision label; commit pinning and full artifact manifest are explicit follow-on tasks.
