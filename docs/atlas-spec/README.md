# Tax — Living Codebase Atlas

**Standalone implementation specification · 2026-12-06 · target baseline `0766493f9198db6f76a1a178f2fe8612d3f06088`**

## Mission

Make Tax itself a traversable, live atlas of its codebase: begin with the whole running application, drill into connected subsystems and actual runtime instances, examine the machinery and exact implementation, follow communication and causal evidence, and invoke explicitly supported operations. The architecture, layout, labels and associations may be manually authored. Runtime identities, state, metrics, observations and command consequences must be real. A catalog of educational diagrams is not the atlas. Preserve the existing workbench and use it as a collection of mechanism templates and detail lenses, not as the application topology.

This specification is self-contained. All normative requirements, diagrams, proposed contracts, implementation mappings, scenarios and gates are in this directory. Repository paths refer to the target checkout or to explicitly marked new files. No previous design archive is needed to execute it. Code snippets are interface specifications, not installed code. All runtime lab modules and atlas modules named as proposed must be implemented.

## Read and implement in this order

| File | Purpose |
|---|---|
| [01-baseline-and-gap-register.md](01-baseline-and-gap-register.md) | Actual checkout review, verified facts, outstanding features and scope decisions |
| [02-product-and-system-architecture.md](02-product-and-system-architecture.md) | Product model, application-wide topology, trust boundaries, non-goals |
| [03-graph-and-navigation.md](03-graph-and-navigation.md) | Graph IDs, edge types, hierarchy, cross-links, semantic zoom, routes and context |
| [04-pages-and-interactions.md](04-pages-and-interactions.md) | Screen-by-screen wireframes and workflows |
| [05-widget-contracts.md](05-widget-contracts.md) | Complete widget inventory, data binding, visual states, actions and acceptance |
| [06-source-atlas.md](06-source-atlas.md) | Git origin discovery, source anchors, commit-pinned links and reverse navigation |
| [07-runtime-instrumentation.md](07-runtime-instrumentation.md) | Actual adapters, self-instrumentation, metrics, ownership, telemetry and control seam |
| [08-data-and-transport-contracts.md](08-data-and-transport-contracts.md) | Descriptor, frames, observations, command and LiveView transport contracts |
| [09-live-lab-runtime.md](09-live-lab-runtime.md) | Full bounded fenced-work reference lab, safety semantics, persistence, scenarios |
| [10-replay-evidence-and-assurance.md](10-replay-evidence-and-assurance.md) | Replay, provenance, independent evidence, laws and gap handling |
| [11-implementation-work-packages.md](11-implementation-work-packages.md) | Ordered implementation and proposed file-level changes |
| [12-acceptance-and-validation.md](12-acceptance-and-validation.md) | Release gates, negative tests, host commands, manual UX review |
| [13-codebase-coverage.md](13-codebase-coverage.md) | Baseline path and symbol mappings, required atlas coverage, legacy mechanisms |
| [14-contract-examples.md](14-contract-examples.md) | Concrete graph, frame, event, control, source and replay examples |

## Delivery definition

The release is a working local Phoenix application at `/` (atlas overview), with connected graph views, real live observations, contextual typed lab controls, exact source links and reverse lookup, and intact `/mechanisms/:id` educational workbench. It includes actual instrumentation and tests, not only fixture screenshots. The entire graph is curated for this checkout, including new lab code once built. Every tracked first-party implementation file is accounted for in a manually reviewed file-to-node coverage manifest; code-only files are not invented runtime actors. Every primary surface has an appropriate complete set of widgets; unsupported quantities have an explicit reason instead of a fake measurement. Source links identify the revision that is actually mapped; external availability is not assumed. No arbitrary code evaluation, remote mutation, generalized discovery, or distributed deployment is required.

**Acceptance posture:** current archive was statically inspected, not modified. The prior handoff records passing host tests, but this environment lacks Mix. New design is proposed, not implemented or runtime-tested. See the baseline and validation sections for exact evidence. Decisions made here: root becomes atlas; original cards stay at existing deep links; GitHub links default to pinned commits rather than mutable `main`; self controls are read-only except the already allowlisted legacy operations; lab is isolated and bounded; source/graph declarations are authored, not inferred. These are intended defaults for implementation review.
