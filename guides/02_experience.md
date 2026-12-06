# The machinery workbench

## Product thesis

The unit of navigation is a **mechanism instance**, not a diagram file. Source is a lens on realization, state is a lens on behavior, a law is a lens on correctness, and an observation is a lens on evidence. A single mechanism identity connects the four. The user should spend less time translating among disparate tools and more time asking whether a guarantee really follows from the machinery.

Tax's UI adopts the visual and epistemic conventions of the supplied `raft_leader_election_split_vote_safety.html`, `single_decree_paxos_quorum_promises_value_adoption.html`, `two_phase_commit_2pc_the_uncertainty_window.html`, and `otp-execution-boundary.html`: restrained dark surfaces, typed paths, visited/current/inspected separation, scenario controls and four inspector questions. It does not import those hard-coded state machines as application truth. The same renderer is driven by structured cards and frames.

## Workbench layout

```text
┌─────────────────────────────────────────────────────────────────────────────┐
│ tax / machinery workbench      revision       connection     repo          │
├───────────────┬────────────────────────────────────┬───────────────────────┤
│ PROJECT / TAX │ mechanism title / family / lens    │ INSPECTOR / node      │
│ Search        │ model  |  real command  | observe  │ knowledge/source/context│
│ Architecture  │ scenario(s) + action controls      │ local observation     │
│ OTP machinery ├────────────────────────────────────┤ what is established   │
│ Distributed   │ SVG graph, current and inspected   │ what remains unknown  │
│ Tax itself    │ labels, legend, zoom, focus        │ protocol action       │
│               ├────────────────────────────────────┤ exact source anchor   │
│ semantic nav  │ history cursor / previous / play  │ assumption envelope   │
│               │ timeline           state / fields │ related mechanisms    │
│               │ laws / derivation / bounded check │                       │
└───────────────┴────────────────────────────────────┴───────────────────────┘
```

The shipped CSS and SVG are a real first design pass. Use native browser text, buttons, ranges, details and SVG groups; avoid drawing readable prose inside a canvas. The workbench is not a grid of decorative dashboards. All data surfaces answer a question. The sidebar is semantic navigation; the central area explains the selected machinery; the inspector disambiguates what each node means.

### Visual vocabulary

| Token | Meaning | Rule |
|---|---|---|
| `#101318` | page | restrained charcoal; no bright gradients as a layout crutch |
| `#171b22` | panel | thin hairline separation, not stacked shadows |
| `#a0b0ed` | cursor / focus | muted periwinkle, never proof |
| `#a2bfa9` | established successful outcome / checked predicate | only within labeled scope |
| `#d0af79` | uncertainty / denied action | not automatically a defect |
| `#d49191` | evaluated violation | reserve for actual negative evidence |
| dotted arrow | declared relation | does not imply observed causal message |
| animated solid edge | modeled consecutive frames that match a declared relation | never inferred from arrival order in Observe |
| dashed node ring | inspection selection | independent of execution state |
| monospaced metadata | IDs, revisions, source lines and formulas | distinguish from narrative text |

Use color and text labels together. Keyboard focus remains visible; Enter/Space on a graph node inspects it; arrow keys seek when focus is not on an editable control. Respect `prefers-reduced-motion`. On narrow screens, mechanism navigation becomes horizontally scrollable, the inspector flows beneath the graph, and the graph has its own scroll surface rather than overflowing the page. An explicit compact list representation remains a follow-on accessibility improvement.

## Interaction model

The browser has ephemeral presentation state: query, inspected node, open law sections, inspector tab, zoom and pinned live cursor. LiveView owns the selected card, scenario and modeled step index. The browser cannot select arbitrary module names or provide executable code; it sends a small action envelope. In real command mode the server resolves the selected curated scenario and starts a bounded task. A local task result is not a law proof. In Observe, the cursor points to an actual retained event, not a hypothetical state.

| User action | Meaning | Ownership |
|---|---|---|
| Select a card | Change mechanism context; update route | LiveView + pure session |
| Search | Filter curated descriptors | Browser (instant); server CLI separately searches tags |
| Select scenario | Reset model frames and cursor | Pure session reducer |
| Seek / play | Advance the selected model cursor | Browser sends intent; server clamps index |
| Inspect node | Ask about declared semantics without time travel | Browser only |
| Source | Select a bundled exact excerpt | Browser; versioned build artifact |
| Run real command | Execute a bounded scenario with fresh run identity | TaskSupervisor and fixture adapter |
| Observe live | Read retained observations for this card | Journal read; LiveView poll |
| Sample app | Sample a specific actual process boundary | LiveView / journal adapter |
| Check bounded model | Explore finite command alphabet with explicit bounds | Pure explorer |

## The next level: projection composition

The current spike uses a common typed graph for dataflow, topology, lifecycle and causal-sequence *labels*. These are not yet distinct specialized rendering grammars. That is a deliberate seam: next, introduce `projection.kind` and projection-specific layouts, while retaining node identities, selection, provenance and inspector schema.

| Projection | First useful renderer | What it must not imply |
|---|---|---|
| State machine | states, guarded transitions, orthogonal regions, current/visited/selected | animation alone proves legality |
| Supervision | process tree with restart strategy, child role and live identity | restart means state restoration |
| Sequence | participant lanes, typed send/receive, explicit causal parent IDs | global wall clock is causal order |
| Pure computation | immutable input/state/output ports, effect boundary, data dependencies | call graph implies data purity |
| Ownership | resources, authoritative state, capabilities, lease/fencing scope | registered name means authority |
| Quorum | member grid, voted/accepted values, intersection, term/ballot | a majority of observations proves a protocol invariant |
| Resource/admission | capacity, held permits, queue and rejects | a sampled gauge proves all historical bounds |
| Law/evidence | requirement-law-obligation-evidence graph, assumptions and scope | evidence for revision A certifies revision B |

Only add specialized primitives where a graph genuinely fails to communicate the concept. Keep an escape hatch to a generic graph and table for unrecognized kinds. A generated explanation must never require bespoke JS for a new protocol; an authored descriptor may include reviewed layout hints, optional inspector blocks and supported visual primitives.

## Product quality target

Measure time from opening a repository to locating the mechanism responsible for a behavior; accuracy distinguishing local observations from global facts; successful replay without reading source first; and ability to navigate from a law to an exact implementation boundary. Run small operator studies on Tax itself and one unrelated OTP application. If a renderer takes longer to understand than the source, simplify the representation rather than adding animation.
