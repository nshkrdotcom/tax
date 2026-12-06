# TAX-SPEC-004 — Build plan and handoff backlog

## P0: first run (blocking)

| Ticket | Work | Exit condition | Main files |
|---|---|---|---|
| T-001 | Resolve Hex deps and compile on Elixir 1.20/OTP 28 | real lockfile; no compiler warnings | `mix.exs`, `config` |
| T-002 | Format and regenerate source bundle | exact hashes pass; formatter check green | `scripts/build_catalog.py`, `priv/catalog` |
| T-003 | BEAM unit/property tests | all intended tests pass; no weakened laws | `test/tax` |
| T-004 | Real LiveView mount and asset bundle | actual browser connects, route/commands update correctly | `assets`, `lib/tax_web` |
| T-005 | Credo/Dialyzer/ExDoc | resolve actual findings; docs menu complete | mix aliases, guides |
| T-006 | Demo two clients + heartbeat | real run filters and shared observation work | Ledger, Journal, LiveView |
| T-007 | Runtime restart/reconnect tests | no false continuity or stale active run claims | Journal, LiveView hook |
| T-008 | Close UI defects | verify actual mobile/focus/reduced motion, large text, long graph labels | renderer/CSS |

The source skeleton and preview are delivered. These are actual remaining engineering gates. Do not confuse the successful offline smoke with T-004. If dependency versions conflict, resolve using the newest compatible non-vulnerable releases, record the choice, and commit `mix.lock`.

## P1: the first demonstration beyond the skeleton

| Ticket | Work | Acceptance |
|---|---|---|
| T-101 | Specialized quorum matrix | show voters/acceptors as roles, term/ballot/choice from model state, selected member inspector |
| T-102 | Sequence lane renderer | explicit modeled/observed causal parents; local unknown outcomes visible |
| T-103 | Typed visual primitives and schema | one mechanism uses two lenses without bespoke HTML; schema validates references |
| T-104 | Editable simulation inputs | operator can select finite capacity, action, member or schedule; validation and run manifest |
| T-105 | Model/real compare | compare exact model expectation with independently sampled real state; unknown and mismatch distinct |
| T-106 | Evidence and task manifest | lifecycle, revision, started/ended, cancellation, errors, observation gaps; no cross-session confusion |
| T-107 | Actual browser test suite | real local endpoint tests for 14 cards and 7 executable fixture adapters, two sessions, disconnect/reconnect |

P1 is a UX milestone, not an automatic-discovery milestone. Prefer one exceptional workflow over twenty extra cards. Do not build Ecto persistence until there is a concrete evidence-retention use case.

## P2: codebase navigation and matching

| Ticket | Work | Acceptance |
|---|---|---|
| T-201 | Trusted project snapshot and source index | revision and file/symbol IDs; exact ranges; no source execution |
| T-202 | Rule/fact store | resolve basic aliases, behavior, callback, call-site and supervision relations with provenance |
| T-203 | Candidate review UI | inspect matched/missing/contradictory facts; accept/refine/reject; no silent promotion |
| T-204 | Code-to-machinery and machinery-to-code navigation | click source symbol to see reviewed/candidate mechanisms; click mechanism to exact anchors |
| T-205 | Second codebase benchmark | held-out known instances; report precision, recall, review cost and misses |
| T-206 | Incremental source change | conservative impact and stale evidence invalidation |

## P3: runtime integration and assurance

| Ticket | Work | Acceptance |
|---|---|---|
| T-301 | Versioned instrumentation adapter | actual source/instance/role/incarnation correlation with safe field schemas |
| T-302 | Bounded remote/local observation | explicit opt-in, auth, loss accounting, sample budgets, no arbitrary tracing |
| T-303 | Model backend feasibility | ExTLA-compatible export of small composed atomic transition model and counterexample |
| T-304 | Independent conformance | harness-controlled barriers, probes and locked laws; seeded mutants rejected |
| T-305 | Durable evidence store | manifests, retention/deletion, revision-pinned trace, restart behavior |
| T-306 | Multi-node fixture | controlled local `:peer` nodes, declared fault world, replay causal schedule only |
| T-307 | Foundry projection adapter | canonical design model with roles, bindings and atomic groups; Tax does not own semantic truth |

## Decision log

- D-01: one Mix project and no database. Optimize developer velocity and coherence.
- D-02: JS/SVG hook, native CSS. Keep one renderer with no React until warranted.
- D-03: curated source anchors, compiled descriptor. Avoid source indexing and arbitrary file access for the first UX spike.
- D-04: actual local experiments but no real distributed algorithms. This yields trustworthy demonstration evidence without scope explosion.
- D-05: finite journal/polling. Acknowledges retained history and observation loss; not durable telemetry infrastructure.
- D-06: separate executable model and observed event contracts. Preserve epistemic distinction from the reference work.
- D-07: explicit deterministic matching before learned retrieval. Keep candidate evidence inspectable.
- D-08: minimal BFS and property tests rather than general formal checker. Formal backend is a separate adapter.
- D-09: current preview is illustrative and self-contained. Never use it as evidence of BEAM execution.
- D-10: proposed GitHub repository URL, MIT 2026, package and docs configuration. No publishing or remote repository creation performed.

Revisit a decision only when measured needs or new requirements invalidate its assumptions. Keep the architecture grounded in the experience and evidence pipeline. The primary innovation is a common semantic/visual contract, not the number of services.
