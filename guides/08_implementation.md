# Implementation and extension

## Strategy: complete the vertical slice before generalizing

A successful spike establishes a repeatable interaction and evidence pipeline, not comprehensive automatic understanding of Elixir. The primary demo uses Tax itself. The running ledger and gen_statem live in `lib/tax/runtime`, so the visualization refers to actual repository source. The endpoint, LiveView and journal are also first-class self-inspection cards. Curated descriptors are a temporary realization strategy; they are not a temporary visual contract.

### Phase A — bootstrap and harden this repository (historical roadmap)

- Preserve the resolved `mix.lock`, run formatter, regenerate source metadata, compile and run tests. Repair compiler, dependency or analyzer findings rather than weakening the laws. Verify the app under Elixir 1.20 / OTP 28–29. Both the historical baseline and the current iteration passed all local BEAM and browser gates recorded in [HANDOFF.md](../HANDOFF.md).
- Verify actual LiveView hook behavior, disconnect/reconnect, multiple sessions, runtime task completion, journal restart and timer shutdown. Validate the included source snippets after formatting.
- Compare a real command run against pure model frames where meaningful, using independent final-state queries. Document differences and observation gaps.
- Add runtime stress and browser automation against the running endpoint; the repository now contains real endpoint and lifecycle suites as well as standalone smoke. Target interactive latency and memory budgets in the requirements supplement.

### Phase B — enrich the experience without changing semantics

Add a small projection registry and at least one specialized lens (quorum matrix or sequence lanes). Keep canonical IDs and evidence correlation across views. Provide an accessible list/table equivalent and a split-view compare of model versus observed trace with explicit unknown fields. Add editable finite simulation inputs (capacity, sequence, ballot or chosen schedule) through validated commands, not arbitrary browser-provided code. Preserve reproducibility by recording model revision and scenario parameters. Introduce a run manifest with start/completion/failed/cancelled/expired statuses and task ownership.

### Phase C — source indexing and matching

Build a revisioned project/source port, parse trusted source snapshots in an isolated indexer, extract symbol/relationship facts, and add code-to-machinery and machinery-to-code navigation. Keep curated cards as reviewed ground truth for matcher evaluation. Implement candidate review and confidence provenance before exposing generated diagrams. Only then consider optional semantic retrieval or language-model assistance.

### Phase D — runtime correlation and independent assurance

Introduce adapters for explicit instrumentation contracts, local process census and safe sampled metrics. Add versioned run artifacts and typed causal IDs where instrumented. Allow an operator to observe a known running application in a controlled environment through an authenticated adapter; do not expose arbitrary tracing or code execution. Use harness-owned tests and probes for real behavior. Test ExTLA or another backend through the small model interface. Add multi-node fixtures via `:peer` and controlled barriers only after the single-node path is solid.

### Phase E — Foundry integration

Separate reusable template from project instance. Add goals/requirements/laws/world/roles/mechanisms/bindings/atomic groups/realizations and evidence relationships with stable identities. A Foundry-style design compiler can supply a canonical model and projection; Tax can visualize it alongside discovered implementation facts. The visualizer never becomes a second authoritative design source. Support design changes with conservative evidence invalidation rather than silently carrying old proof claims forward.

## Add one mechanism

1. Decide the kind: executable model, reviewed walkthrough, real adapter, observe adapter, or a combination. Define assumptions, semantic state, action vocabulary, failure family and a law. Do not start with SVG coordinates.
2. Implement a pure `initial/0`, `step/2`, `laws/1` module if executable. Add it to the trusted registry in `Tax.Core.Model`. Use explicit immutable values. Write tests for normal behavior, invalid action, failure and negative predicate cases.
3. If real execution is meaningful, implement the smallest adapter in `Tax.Runtime.Experiments`; use existing supervisors where possible. Add it to the allowlist. Bound time, input and resources. Report a sampled result; clean up the fixture. Do not make a new OTP process just to store a static descriptor.
4. Add a curated card in `scripts/build_catalog.py` with stable IDs, semantic node descriptions, typed edges, scenarios, law records, assumptions, related IDs and exact source marker(s). Coordinates are presentation hints. Add model/adapter evidence mode correctly. Source markers are `# tax:source name`.
5. Format, run `python3 scripts/regenerate.py`, verify source hashes, run tests and the browser smoke. The existing renderer should render it with no per-card JS. A truly new visual primitive belongs in the generic renderer registry.
6. Update `guides/10_catalog.md` and the acceptance matrix. If the law check is only a proof sketch, keep it not evaluated. If adding to a distributed model, state explicitly what is excluded.

## Tool/library decisions

| Tool | Decision and justification |
|---|---|
| Elixir 1.20 + OTP 28 | current intended language/runtime; pure semantics plus actual OTP |
| Phoenix 1.8 / LiveView 1.2 / Bandit | real application shell, connection lifecycle, safe route and event integration |
| Vanilla JS modules, SVG, native CSS | immediate shared renderer with minimal JS toolchain; no React until component complexity warrants it |
| esbuild | bundle LiveView JS and CSS without npm application dependency |
| Jason | versioned JSON descriptor, frames, run payload |
| Telemetry | existing low-overhead extension seam; curated emissions only |
| ExUnit and StreamData | examples, state properties and actual adapter tests |
| Credo, Dialyxir, ExDoc | code quality, type analysis, published guide navigation |
| Python dev scripts | reproducible initial curated assets and browser smoke; no runtime Python |
| ExTLA / Lean / ELK.js / SQLite | evaluate in later phases, not current dependencies |

This choice minimizes system integration effort and maximizes investment in semantic/visual UX. It is not a claim that these are forever-optimal choices. The version constraints use recent stable Hex releases checked on 2026-12-05; the supplied lock was resolved at the baseline and verified locally on Elixir 1.20.5 / OTP 29. See the version/source record in `docs/design/05_references.md`.
