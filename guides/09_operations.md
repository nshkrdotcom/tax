# Local operation, resource budgets and safety

## Local-only spike

The endpoint binds `127.0.0.1:4000`. The development and test secrets are deliberately local placeholders. Production config requires a real `SECRET_KEY_BASE` when `PHX_SERVER=true`, but the app is not public-deployment ready: no authentication/tenant isolation, authorization model, persistent run ownership, rate limiting beyond bounded fixtures, production CSP, comprehensive reconnect or audit guarantees. Do not proxy it to the public internet. Keep the app and fixture runtime on a trusted developer machine. Only synthetic known fields are recorded, not arbitrary application messages, paths, credentials, stack dumps or user data.

### Control boundaries

- Browser intents are finite action names and curated IDs. No shell command strings, user-selected module names, dynamic atoms, raw BEAM tracing, arbitrary fault injection or arbitrary file access. Source snippets are compiled into the curated bundle; GitHub source URLs target a proposed branch.
- Real adapters start only local isolated fixtures. The supervisor restart fixture terminates its own child, never the application ledger, endpoint or arbitrary process. The task fixture performs a small finite calculation. `:gen_statem` confirmation is a fixture value, not a fabricated durable database effect.
- The trusted local CLI syntax extractor parses but never evaluates source; parsing may allocate atoms. It is not suitable for hostile input. A future indexer should run separately with hard resource and trust boundaries.
- A bounded explorer runs only registered pure models with fixed action alphabet and caps. It does not invoke arbitrary functions supplied by a browser.

## Budget and loss

| Resource | Current design bound | Caveat |
|---|---|---|
| Retained observation queue | 256 total records | journal mailbox not hard bounded; events before ingestion may be lost |
| Active supervised task children | 16 | nested task can fail at capacity; no global per-user fairness |
| Live command deadline | 10 s | cancellation is local, not rollback |
| Isolated ledger commands | curated finite sequences; 1 s call timeout | a timed-out caller does not prove the command failed |
| Supervisor observation | 50 × 10 ms retry sleep plus calls | scheduling makes wall time approximate |
| PubSub receive / Task yield | 500 ms per fixture | timeout is a scoped observation |
| Shared ledger heartbeat | schedule 2.5 s after reporting | instrumentation perturbs timing; test disables it |
| Live observation poll | 1 s per session; journal reads only for observation or a selected run | overhead scales with sessions; optimize only after measurement |
| Model explorer UI | depth 4, 512 states | finite command alphabet; state cap yields inconclusive |
| CLI explorer | depth ≤ 6, state cap 2,000 | not exhaustive over arbitrary inputs |
| Local AST source | 256 KiB parser input | regular file checked before bounded read; trusted operator only |

The shared pulse is one bounded ledger-owner callback and never releases a key
it did not acquire. Two competing callers cannot interleave their pulse state
transitions. The snapshot index caps total bytes and files and rejects symlinks.

A `GenServer.call` may block the caller and a timeout does not cancel server work. Journal append is synchronous at a bounded fixture rate, chosen for simplicity. On collector failure, observation submission returns an unavailable error; application state is not rolled back merely because instrumentation failed. The journal is volatile; restart creates new epoch and loses history. Do not treat journal success as a durable acceptance boundary. The task monitor detects absence of a result, not absence of effects.

## Operational checks

Run the real command and observe mode in separate tabs. Record actual sequence/head/retained counts. Verify that an observation is not automatically interpreted as a complete machine state. Kill or restart only the isolated test fixture, and verify a new child identity without promising restored state. Run `python3 scripts/check_live_restart.py` and `python3 scripts/check_live_lifecycle.py` with port 4000 free to check epoch change, active cancellation, deadline, eviction, capacity and old cursor handling. Test slow/disconnected clients, no unbounded poll timer accumulation, task cleanup on session termination (disconnect alone need not terminate a surviving session), and source anchor staleness after a source edit. Treat task capacity errors, event loss and unavailable sources as visible states.

## Production path (not implemented)

Authenticate operator and project identity; authorize per-project source, per-adapter observation and per-run command; split read-only observer from controller; audit control commands independently; isolate untrusted repositories and parsers; enforce per-run memory/time/rate limits; use field schemas and redaction; cap client subscriptions; encrypt transport and restrict node connectivity. Introduce durable, revisioned run manifests and storage only after retention and deletion requirements are agreed. For remote BEAM instrumentation, prefer explicit adapter contracts and narrowly scoped opt-in metrics over unrestricted tracing. Retain dropped-record counts and clock-domain metadata. Validate that disabling instrumentation leaves runtime semantics unchanged.
