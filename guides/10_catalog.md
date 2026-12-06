# Curated mechanism inventory

The catalog is intentionally broad enough to demonstrate machinery-oriented navigation, but small enough to review end-to-end. Every card uses one renderer. The JSON bundle and source hash validator are the exact machine-readable inventory. This guide is the human-facing coverage map.

| ID | Mechanism | Model mode | Actual runtime path | Laws / obligations |
|---|---|---|---|---|
| `core` | Functional core / imperative shell | illustrative dataflow | none; related real shell cards | CORE-1 |
| `genserver` | GenServer / state ownership | Admission model | isolated ledger command; shared heartbeat | CAP-1, CAP-2 |
| `delivery` | gen_statem / uncertainty | Delivery model | real gen_statem calls with fixture confirmation | DEL-1, DEL-2 |
| `task` | Task / monitored work | illustrative lifecycle | TaskSupervisor async_nolink + yield | TASK-1 |
| `supervisor` | Supervisor / restart boundary | illustrative topology | isolated permanent child restart | SUP-1 |
| `registry` | Registry / local identity | illustrative topology | run-scoped register/lookup/unregister | REG-1 |
| `pubsub` | PubSub / delivery | illustrative sequence | local subscribed topic + receive | PUB-1 |
| `admission` | Bounded admission | Admission model | isolated ledger; shared heartbeat | CAP-1, CAP-2 |
| `fence` | Fenced idempotent sink | atomic map abstraction | no durable sink adapter | FEN-1 |
| `raft` | Raft / election safety | fixed three-voter election abstraction | no cluster adapter | RAFT-1 |
| `two-phase` | 2PC / uncertainty window | one-participant abstraction | no storage/transaction adapter | 2PC-1 |
| `paxos` | Paxos / value adoption | fixed three-acceptor sequential abstraction | no distributed adapter | PAX-1 |
| `journal` | Observation journal | illustrative retention | actual retained journal sample | OBS-1 |
| `liveview` | LiveView / self-inspection | illustrative dataflow | actual handler mailbox sample | LV-1 |

Counts: 14 cards, 19 scenarios, 17 law records (CAP-1 and CAP-2 appear on both admission and GenServer). 30 exact source anchors, including repeated anchors where the same source realizes more than one card. Seven executable local command cards. Six pure model modules registered for seven card IDs. Two actual self-observation cards. Model-only distributed abstractions are not complete protocol implementations.

## Why these mechanisms

The source archive includes Raft split-vote safety, single-decree Paxos, 2PC uncertainty, OTP-to-foreign execution lifecycle, and an execution-boundary stack. Their epistemic vocabulary generalizes: authority, effects, state ownership, local knowledge, lifecycle, admission and recovery. The initial Tax catalog deliberately covers actual OTP primitives and its own application alongside three recognizable textbook protocols and fenced effects. This is a better test of a universal renderer than implementing dozens of near-identical state machine pages.

## Next coverage rings

| Ring | Add after first gate | Why |
|---|---|---|
| OTP core | links vs monitors, DynamicSupervisor, child restart intensity, process mailbox, Agent, ETS ownership/heir, timers | common structural features and concrete lifecycle lenses |
| Concurrency | bounded producer/consumer, backpressure, pool/permit lifecycle, cancellation, queue saturation, retry budget | connect local state and resource observations to laws |
| Distributed | heartbeat failure detector, lease/fencing, replication/log, quorum read/write, anti-entropy, vector clocks, idempotent consumer, outbox/inbox, saga | multiple knowledge/authority boundaries; avoid implying real implementation from model |
| Platform | Phoenix request/LiveView lifecycle, Ecto transaction, Oban-style job execution, database connection pool | common real-world Elixir machinery; use explicit adapters and independent probes |
| Cross-boundary | OS ports, external workers, remote effects, uncertain acknowledgements, resource cleanup | reinforce ambiguity and authority concepts in reference archive |

Coverage is not a count of cards alone. For each ring choose one end-to-end mechanism with reviewed semantics, real code anchor, representative scenario, actual observation or explicit model-only classification, law derivation and negative example. Add specialized lenses only when the general renderer cannot faithfully convey the machinery.
