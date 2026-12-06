# TAX-SPEC-001 — Requirements and constraints

**Status:** proposed v0.1 spike baseline. **Product owner:** repository maintainer. **Scope:** local developer, curated Tax reference codebase. All performance figures below are targets pending measurement, not claims.

## Goals and intent

G1. Reduce cognitive translation cost between implementation, mechanism semantics, failure behavior and correctness obligations.

G2. Demonstrate a compelling visual language for both pure functions and stateful OTP machinery before investing in arbitrary-project indexing.

G3. Connect the visual language to actual local code execution and ongoing runtime observations. Maintain explicit uncertainty instead of inventing state.

G4. Establish a stable intermediate representation allowing future traditional recognition, generated projections, formal checkers and independent implementation conformance without redesigning the UI.

## Mandatory requirements

| ID | Requirement | Acceptance measure | Current realization / status |
|---|---|---|---|
| R-01 | Curated semantic navigation for one repository | All 14 cards selected with same renderer; no per-mechanism HTML | catalog and renderer; preview checked |
| R-02 | Independent execution and inspection cursors | Inspect another node while current frame stays fixed | JS state; preview checked |
| R-03 | Interactive scenarios, seek, playback | Every frame can be revisited deterministically | Session/Model and renderer; browser checked with fixture |
| R-04 | Exact source anchoring | File SHA-256, path, inclusive line range and exact excerpt | builder and validator; checked |
| R-05 | Laws, premises, derivations and scope | Every mechanism has at least one law/obligation, proof status not conflated | 17 records; UI and model laws |
| R-06 | Real local command path | At least one pure core and actual state owner execute a common curated command sequence | seven adapter IDs; BEAM verification pending |
| R-07 | Observe already-running machinery | Shared ledger runs without browser; second client sees retained events | heartbeat and journal; BEAM verification pending |
| R-08 | Self-inspect Tax | Explicit real mailbox and journal metadata samples | LiveView and journal adapters; pending |
| R-09 | Separate semantics and observation | Provenance, no unearned green law status, no inferred live causal edges | model/frame/event contract and renderer |
| R-10 | Bound local work | Retention, task capacity, command and explorer bounds documented | journal 256, tasks 16, explorer capped; pending BEAM measurement |
| R-11 | Minimal OTP state | Long-lived processes justified by resource ownership/lifecycle | process table TAX-SPEC-002 |
| R-12 | Traditional discovery seam | AST feature extraction and ranked candidate explanations | trusted local CLI; tests pending |
| R-13 | No arbitrary command or file access from web | Only finite action and mechanism IDs resolve to reviewed adapters | router and handle_event allowlist; tests pending |
| R-14 | Reproducible skeleton and documentation | Elixir >=1.20, MIT, guides and ExDoc menu, checks, source assets | delivered; first-run quality gates pending |
| R-15 | Graceful missing evidence | Empty/unavailable/evicted states remain explicit | journal metadata, UI status; restart and disconnect testing pending |

## Quality scenarios

Use stimulus/source/environment/component/response/measure rather than vague qualities.

| Scenario | Stimulus and environment | Required response | Target measure |
|---|---|---|---|
| Q-01 local navigation | operator selects mechanism, 14 cards, warmed local UI | render selected card and inspector without stale selection | <150 ms p95 on target workstation |
| Q-02 playback | operator scrubs during model mode | clamped cursor; correct frame, law status, no side effects | <100 ms p95 for local session |
| Q-03 live lag | ongoing heartbeat, one local observer | show retained samples and freshness | ≤2 poll intervals under low load |
| Q-04 retention | >256 ingested events | finite retained queue, explicit eviction, no invented continuity | 256 retained; accurate head/evicted |
| Q-05 isolated failure | permanent fixture child stopped | observe replacement or deadline failure; no claim of restored state | 500 ms nominal observation budget |
| Q-06 disconnected client | socket interrupted | retain last view as stale, disable control actions, reestablish authoritative selection | reconnect test required |
| Q-07 invalid input | unknown mechanism/action, malformed cursor | reject or ignore safely; no arbitrary dispatch | negative integration tests |
| Q-08 source revision | anchored file modified or formatted | validator rejects stale excerpt/hash | deterministic failing check |
| Q-09 accessibility | keyboard only, reduced motion, 390 px viewport | semantic controls, no page overflow, visible focus; graph scroll | smoke plus manual accessibility audit |

## Non-goals and delegated decisions

No general arbitrary codebase navigation in v1; no claim of arbitrary program understanding. No production multi-tenancy, arbitrary remote tracing, arbitrary execution, full Raft/Paxos/2PC, durable effect sink, complete causal reconstruction, automatic proof, or general-purpose model checker. No requirement for React, SQL, LLMs, database server or extra service. Decisions delegated to the spike architect: single Mix project, curated reference repo, vanilla JS/SVG, 1 Hz poll, bounded local ring, explicit finite action alphabet, static source snapshots, and separate offline preview. These are reversible choices, not requirements for the eventual platform.

## Closure criteria

The spike is implementation-ready after review of the descriptor contract, model assumptions, process ownership and negative evidence semantics. It is demonstration-ready only after the BEAM gates and actual two-client demo pass. It is not production-ready until operational and security obligations are resolved. A later expansion must preserve provenance and source correlation, validate generated instances, and not weaken formal claims to fit observed data.
