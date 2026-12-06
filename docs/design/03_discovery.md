# TAX-SPEC-003 — From curated descriptions to arbitrary codebases

The hard problem is not drawing SVG. It is deciding *which* machinery exists in a repository, which fragments realize it, and which claims are warranted. Treat this as an evidence-driven compilation pipeline. The v1 static project is a vertical slice, not a general scanner.

## Proposed compiler passes

| Pass | Input → output | Deterministic obligations |
|---|---|---|
| P0 Snapshot | Git revision or trusted source bytes → project identity | content hashes; exclude generated/dependency files by policy; no silent revision switch |
| P1 Index | snapshot → symbol/file/range table | parse without execution; record failures; bounded worker |
| P2 Facts | AST/metadata → behavior, calls, child specs, state and effects | provenance per fact; unknown dynamic resolution remains unknown |
| P3 Candidate | facts + template rules → candidate bindings | positive/negative/missing evidence; transparent scoring |
| P4 Resolve | candidate + review → instance | validate slots, authority scope, effects, identity and typed ports |
| P5 Obligate | instance + laws + assumptions → obligation graph | derive missing proof/test/observation requirements |
| P6 Project | instance + selected lens → generic projection | validate graph endpoints, source/evidence IDs, layout constraints |
| P7 Correlate | actual adapter events + instance/revision → partial observed projection | do not invent state, causal links or complete coverage |
| P8 Revalidate | changed revision → affected instances and evidence | conservative dependency invalidation |

Today P0–P2 are mostly curated and a small trusted AST extractor; P3 is the explicit matcher; P4 is authored review; P5–P7 are handcrafted descriptor/law/adapter wiring; P8 is file hash validation. The future architecture replaces each pass without changing the visual contract. A candidate rank score is not a truth score.

## Example pattern family

A local state owner candidate is supported by a behavior declaration, callback signature and dataflow through callback state. A child-spec reference can link it to a supervisor. A call site is a separate observed or declared relationship. To establish exclusive mutation, inspect every write boundary and dynamic invocation; otherwise record `exclusive_mutation: unknown`. A distributed state-owner candidate needs separate evidence for authority scope and sink enforcement. The fact that a module is called `Leader` or a function is called `acquire` does not establish consensus or fencing.

Build a small relational fact store indexed by `(revision, symbol, relation)`; support joins such as `declares_behavior(M, GenServer) ∧ callback(M, handle_call/3) ∧ child_of(M, S)`. A second rule can connect state ownership to callers or registered identities. Rule clauses should expose missing prerequisites and contradictions. Use conventional source parsing and graph matching before learned methods. Use a reviewed corpus of known positive and negative examples; measure false positives on plain functions named like protocols.

## Runtime mapping

Do not use raw PIDs as permanent IDs: they are node/VM-epoch scoped and can change. An instance key is stable across observations of the same logical role; a process incarnation has a separate identity. A runtime adapter declares which source anchor, instance role and event schema it can produce. Bind actual identity using process registration, supervision child identity or explicit instrumentation metadata under a revision. If uncertain, present multiple possible bindings. Separate operation, attempt, epoch, run and event IDs.

Example future runtime event binding:

```yaml
project_revision: git-sha
instance: inventory/admission@2
role: local_owner
incarnation: node-epoch:process-token
run: experiment-17
event: e-42
source_anchor: file-hash:line-range
kind: transition_observed
fields:
  permits_held: 2
causal_parents: [e-41]
provenance: observed
```

Only explicit parent IDs from a trusted adapter establish a causal relationship. Causal traces may be partial and contain gaps. A wall timestamp is not a cross-node logical clock. Read-only snapshots and samples must carry observer, scope and capture conditions.

## Projection registry and visual compiler

A canonical projection is typed nodes, relations, groups, annotations, stable references and optional execution state. Each lens declares supported primitive types and fallback behavior. Use deterministic layout as a separate pass; authored templates can supply lane and ordering constraints. When generated graph exceeds a complexity budget, collapse subgraphs with meaningful boundaries and preserve expandable details. Never hide unknown edges by drawing invented straight-line control flow.

The renderer registry should expose `render(projection, selection, execution, viewport)` plus hit-test/selection semantics. The model is independent of the renderer; the renderer is never the source of verification or code identification. For interactive generated explanations, validate graph and inspector schema before rendering. Sanitize text and allow only trusted source routes, not arbitrary HTML. Build a fallback accessible table. Evaluate larger layout tools (ELK.js, layered graph) only after measuring a real generated graph.

## Integrating learned assistance later

A language model may suggest mechanism candidates from code slices or explain likely relationships. It must cite exact source facts, produce structured candidates, and expose unresolved assumptions. The deterministic compiler validates all references. Review promotions into the knowledge library. Compare retrieval and ranking against the conventional baseline with held-out codebases, precision/recall and human review cost. A model's confidence cannot change law status. Do not build an agent swarm or vector database before the baseline demonstrates an actual retrieval gap.

## Versioning and scaling

For v2 store immutable snapshots, fact tables, template versions, bindings and evidence manifests on disk. Use SQLite only if indexed queries and concurrent access warrant it. Source excerpts are always revision-addressed. Cache projections by instance/revision/lens and invalidate on dependency change. Do not treat identical file path as identical code. Limit indexer resources, parser inputs, graph size and generated rendering payload. The current spike deliberately uses the same repo for demo and curated source ground truth, so these are planned interfaces, not implemented capabilities.
