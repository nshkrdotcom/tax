# 09 — Live fenced-work laboratory

## 1. Runtime shape

The reference app is a deliberately small, real execution service; it is not a production distributed job runner. Two independently scheduled OTP workers compete for logical job authority inside one VM. A lab channel controls selected message deliveries, not the entire BEAM network. Tax.Self observes the existing application without injecting faults. This lab is one subsystem of the whole-codebase atlas; the same graph, source links and widgets expose the rest of Tax. It is opt-in in local development/test, never required for static atlas navigation.

```text
Tax.Supervisor (existing, :one_for_one)
  +-- Phoenix.PubSub, Registry, Journal, TaskSupervisor, Ledger, Endpoint
  +-- Tax.Lab.Supervisor (:rest_for_one)
       +-- Controller            run / command lifecycle, bounded job queue
       +-- Runs (DynamicSupervisor, one active run child)
       |    +-- RunSupervisor (:one_for_one)
       |         +-- Pool        permit owner, monitor attempt incarnations
       |         +-- Store       physical owner of Authority + Sink roles
       |         +-- Channel     explicit asynchronous envelopes + fault rules
       |         +-- WorkerSup (:one_for_one)
       |              +-- Worker A (:gen_statem)
       |              +-- Worker B (:gen_statem)
       +-- Lab observation subscription (read-only; shared sampler service outside run tree)
```

Register actual processes with fixed server-side names or Registry keys scoped by run and role; never create atoms from input. The controller resolves instance IDs and validates target generation before operations. Runtime startup order: Journal, Pool/Store/Channel, WorkerSup, then controller marks run ready after independent probes and baseline. Supervisors declare restart intensity; repeated crashes mark lab unavailable rather than spinning. Avoid controller/worker synchronous call cycles. Workers never call controller synchronously while it is waiting for them; messages and bounded requests are sufficient. Controller actions involving `:sys` run in supervised bounded tasks, not in a LiveView callback.

| Module | Responsibility / state | Does not do |
|---|---|---|
| `Tax.Lab.Controller` | Run lifecycle, pending jobs, attempt allocation, recent command status, script state, explicit handoff, monitors, watchdogs | Fabricate commits, infer successful execution from timeout |
| `Tax.Lab.Pool` | Capacity, set of held attempt IDs + owner incarnation, acquire/release, monitor cleanup | Release on pause or assumed death |
| `Tax.Lab.Store` | Per-job active authority, payload identity, committed result, commit count, persistent record when enabled | Separate remote authority check, arbitrary external effect |
| `Tax.Lab.Authority` | Optional pure facade / API to Store.activate; no independently mutable epoch | Mint an active token before sink enforcement |
| `Tax.Lab.Channel` | Message IDs, bounded pending envelopes, hold/drop rules, sends/observes forwarding and suppression | Claim ordinary timeout proves packet loss |
| `Tax.Lab.Worker` | Local state machine, attempt identity, believed token, asynchronous request/reply, timeout and evidence reconciliation | Authoritative store mutation except through Channel; blind retry |
| `Tax.Lab.Scenarios` | Declarative sequences and independent barrier predicates | Sleep-based tests or simulated live observations |
| `Tax.Lab.Instrument` / `Tax.Self` | Curated snapshots and commands / read-only self probes | Mutate state through snapshot calls |

Start with pure Store/Pool transition tests, then real process shells. The ordered children of Lab.Supervisor are Controller, Runs and Lab observation subscription (the shared sampler coordinator is outside the run tree). Controller.init must not synchronously call Runs before it exists; start/reset from a readiness handshake after all children are available. Use a temporary RunSupervisor child so a dead run does not silently reappear. A Controller restart tears down Runs and Lab observation subscription via rest_for_one; the replacement controller starts with no active run and requires an explicit new reset. If Runs dies independently, Controller monitors it, invalidates the run and blocks until reset. Preserve the outer Tax.Supervisor and observation plane. `Tax.Core.Admission` can supply acquire/release rules with lab resize/monitor logic; `Tax.Core.Fence` has the correct exact-epoch idea but not ownership, per-job scope or persistence. Extend or wrap pure logic in `Tax.Lab.StoreLogic`, keeping legacy card laws and meanings unchanged. `Tax.Core.Delivery` describes a single modeled attempt (`unknown`, fixture confirm, no blind retry); use its compatible transitions or a dedicated lab attempt kernel. Do not mislabel reconciliation, rejected states or B's new attempt as transitions the legacy model implements. Add curated lab interiors with actual source anchors where needed.

## 2. The fencing correction: minting is not revocation

A `token >= sink.fenced_epoch` guard is a valid high-water fence pattern for certain semantics. It does **not** establish that an old token is rejected from the moment an external authority issues a newer token: until the newer token reaches the sink, the old token can still pass. It also accepts future tokens unless separately authenticated/validated. That would undermine the intended experiment.

Chosen semantics: **activation at the enforcement boundary is the authority transfer**. Store holds the current activated `(scope, epoch, owner incarnation, attempt_id)`; it serializes both activation and commit. The logical Authority and Sink tiles share Store's physical identity and atomic-group annotation. No independent authority GenServer or asynchronous validation edge. This is equivalent to a small local trusted authority+effect service, not a consensus algorithm.

```text
                   one physical Store owner
              +-----------------------------------+
 activate ----> check scope + expected old epoch  |
              | install next epoch + owner       |----> grant after installed
              |-----------------------------------|
 commit ------> check active epoch + owner       |
              | check stable key + payload        |
              | dedup or install effect           |----> result / rejection
              +-----------------------------------+
                    no interleaving inside a step
```

Per-job scope (`job_id`) and operation key (`job_id`) happen to match for this lab but remain distinct typed values. Each job record binds the immutable normalized payload. At submission allocate job ID; accepted queue submission is volatile, not durable. Store initializes authority record on first activation. `activate(scope, expected_epoch, new_attempt, owner_incarnation, payload)` rejects mismatched old version or incompatible payload; it increments epoch, binds the owner and returns a token only after state installation. Use a run namespace and monotonic positive integer within a scope, with a finite configured cap (no wrap). Controller only activates for a real admitted attempt. On worker DOWN mark permit/worker lifecycle; do not automatically revoke/advance epoch. Explicit takeover changes active authority. A reset creates a new run namespace and stops all old envelopes; old epoch 1 cannot address new run epoch 1.

Commit request: `(run_id, scope, epoch, attempt_id, owner_incarnation, operation_key, payload, message_id)`.

| Order | Guard / action | Outcome |
|---|---|---|
| 1 | Run, scope, payload encoding, attempt and token shape valid | Otherwise `invalid` |
| 2 | Exact active epoch and owner/attempt match | Otherwise `stale_authority` / `invalid_authority`; no effect |
| 3 | Payload differs from immutable payload bound to operation/scope (including existing key) | `payload_conflict`; no effect |
| 4 | Existing key with equal payload | `duplicate_reused`, return prior committed result; no new mutation |
| 5 | New key | Install one result, increment count, report `committed` only after selected persistence boundary |

Read-only reconciliation `lookup_result(run, scope, key, expected_payload)` is independent of write authority; same payload result is evidence, missing record only proves absence in the sampled authoritative store version (not that a pending earlier request can never commit). No automatic retry merely because lookup is empty. An authorized new attempt may commit the same key; Store rechecks authority and dedup. Conflict never overwrites. A stale request cannot create a new effect even before B makes its first write. Use the existing local Store owner as enforcement, not a cached worker belief.

## 3. Persistence choice and fault envelope

W4 uses memory only, explicitly labeled `volatile`. W5 uses one bounded JSON record in a lab-owned file on a supported local filesystem, not DETS. The record holds schema version, run ID, monotonically increasing record version, all scope authority records, dedup records and committed effect count. One Store is the sole writer. Use a trusted configured directory, fresh run namespace, separate test temp directories; never accept paths from the browser. No extra database dependency. Keep storage code small.

For every activation or new effect, compute the next whole record, encode and validate it, create a unique temporary file **in the same directory**, write all bytes, check `:file.sync/1`, close successfully, then replace the target with `File.rename/2`. Check each result. Install the new in-memory record and emit successful activation/commit/reply only after the replacement succeeds. Never delete the old target first, never reuse a partially written temp file, never treat orphan temps as committed. Use a supported same-filesystem atomic-replace environment (POSIX local filesystem is the initial profile); prove support by an actual host test, not an assertion about all platforms. A single writer and serialized Store are required. Handle open/write/sync/close/rename errors; clean up temps best-effort. If the outcome is ambiguous, block the run; don't return a known-not-committed result without evidence. Do not retry a mutation with a fresh identity.

```text
old committed record -> compute whole next record
                                  |
                        write same-dir temp
                                  |
                          sync + close OK
                                  |
                     rename over target OK
                                  |
                       install memory state
                                  |
                   emit success / grant / reply
```

The acceptance experiment is deliberately narrow: kill only the Store owner **after an acknowledged replacement and a quiescent barrier**; reopen the existing file in the same VM, validate record version/run/schema, compare exact authority/effect records and commit count with an independent file read and Store snapshot. Verify new PID/incarnation and unchanged logical identity. No DETS open/close races, no repair path. File sync does not by itself sync the directory entry; no claim of power-loss durability, arbitrary VM/OS crash recovery, multi-writer safety, or transactional database semantics. Directory fsync and crash consistency across storage/system failures are outside scope. Check actual replacement semantics on the installed OS/filesystem. [OTP file API](https://www.erlang.org/doc/apps/kernel/file.html).

Controlled restart: controller closes admission to Store mutations, waits for Channel and Store in-flight work to drain (no unaccounted held envelopes), obtains acknowledged record/version, arms one expected-restart permit bound to old Store incarnation, then kills the owner. Store may reopen existing state, but serves no writes until Controller verifies expected replacement, current run and file contents; the expected restart is consumed once. Unexpected Store DOWN, malformed/missing file, uncertain mid-mutation outcome, or wrong restart context blocks the run. Never initialize empty state for an existing namespace. A volatile restart deliberately loses records and blocks the old run. Reset starts a new namespace, never revives old authority; new controller/VM does not auto-recover prior run files. Clean old test/lab files and orphan temps at safe reset/shutdown only. The persisted effect itself is the synthetic local file mutation; no external effect is claimed.

## 4. Job, attempt and resource lifecycle

Controller holds a bounded pending queue (8) and at most 32 jobs per run. Queue acceptance is not durable acceptance. At capacity or job cap, return a visible rejection. New jobs get synthetic payload; reject reused key with different payload. A worker is eligible only if idle, alive and not suspended; controller requests Pool permit for a fresh attempt ID before activating authority and dispatching. Pool tracks `{attempt_id, owner_incarnation}`. One active attempt per worker; old paused or uncertain attempt continues to occupy permit until observed terminal/stop/DOWN. On real monitor DOWN release only exact owned attempt, idempotently. Do not release based on timeout; do not reuse attempt ID. Resize down below held count is rejected; no forced cancellation. Capacity may exceed two workers but actual concurrency never exceeds available workers; show both limits. Pending jobs drain only when resources and authority ready. No unbounded mailbox-based backlog: ingress only through controller and capped channel.

Worker state machine (new lab template):

```text
 idle -> admitted -> running -- matching committed/reused --> done
                         +-- matching definitive rejection --> rejected
                         |
                     local deadline
                         v
                       unknown -- matching committed/reused --> done
                         +-- correlated definitive rejection --> rejected
                         |
                         +-- lookup absent/unavailable --> unknown (unresolved)

 DOWN / suspension are runtime observations, not protocol conclusions.
```

Use `:gen_statem`, asynchronous correlated messages via Channel, and an attempt-qualified `state_timeout`. Manual default 5 s; tests use a short configured timeout and explicit observation barriers. OTP suspension does not freeze VM timers. After resume a timeout may be processed before or after a delayed reply. Correctness is independent of order: both `running` and `unknown` accept an authoritative matching committed/reused result or a definitive rejection for the current request. Match run, scope, operation, attempt, message and worker incarnation; validate actual Store reply provenance through Channel. `stale_authority` / `payload_conflict` prove only that this correlated write was rejected, not that no earlier effect exists. If outcome of another request remains unresolved, retain that uncertainty separately; v1 allows one in-flight write per attempt. A matching positive independent lookup can establish the existing result. Empty/unavailable lookup leaves `unknown` with unresolved reason; it is not a terminal rejection. For this slice do not make `unresolved` a new terminal state. Ignore stale timeout/reply from earlier attempts; duplicate terminal messages do not release twice or change terminal result. Release permit exactly once on a definitive terminal transition or actual DOWN, never merely on timeout. `:sys.suspend/2` and `:sys.resume/2` are bounded system commands; status and mailbox probes may still work while suspended but are not guaranteed. See [OTP gen_statem](https://www.erlang.org/doc/apps/stdlib/gen_statem.html), [OTP sys](https://www.erlang.org/doc/apps/stdlib/sys.html).

Controller restart destroys old run descendants through the Lab rest_for_one boundary. Startup requires reset, not inferred recovery. Pool/Channel unexpected loss invalidates run and must fail closed: their replacements start blocked until new reset, old Store accepts no newly scheduled mutations in the blocked run (controller invalidates its write gate, or terminates run); already accepted in-flight effects may have occurred and must be reported as uncertain. Do not imply monitor detection instantaneously rolls back work. Worker DOWN and explicitly armed quiescent Store restart are the supported exceptions. A new worker starts idle with a new incarnation and no inherited local token.

## 5. Channel and controls

Channel receives bounded envelope, records actual arrival, either forwards to Store or retains it in the hold queue; Store replies asynchronously to Channel, which forwards or suppresses to the worker incarnation. Channel monitors the actual Store PID and binds each forwarded request to that Store incarnation and correlation ID. On Store DOWN, clear/mark affected pending responses as outcome unknown; notify current workers/controller with a correlated storage-unavailable observation (not a definitive rejection). Do not automatically forward old envelopes to a replacement or accept replies from an old incarnation. Resolve the new Store only after the expected-restart readiness barrier; unexpected DOWN blocks/reset as above. Distinguish held, never-forwarded envelopes from already forwarded uncertain effects. On normal restart require no pending/held envelopes; tests force unexpected DOWN with an in-flight request and verify no stranded request or false not-committed claim. Avoid a synchronous Store call in Channel's loop that prevents inspection; use request/reply messages or a bounded task with correlation. Explicitly distinguish sent, received by channel, held, delivered to Store, Store result, forwarded reply, suppressed reply, and worker observed reply. A send is not delivery. Only `message_dropped` emitted by the component that actually suppressed a specific envelope warrants a red broken edge. Fault rules are one-shot and match direction, attempt/message/worker; expire or clear at reset. Do not invent network partitions in a single VM.

| Command | Target and arguments | Observed completion / constraints |
|---|---|---|
| `submit_job` | controller; job_id, payload | Queue record or explicit rejection; optional scheduling follows |
| `surge_load` | controller; count 1–8 | Bounded accepted/rejected counts; not arbitrary load injection |
| `set_capacity` | pool; value 1–4 | Actual Pool snapshot; reject below held permits |
| `pause_worker`, `resume_worker` | A/B, expected incarnation | bounded `:sys.suspend/2` / `:sys.resume/2`, verify system status; normal messages may queue |
| `crash_worker` | A/B, expected incarnation | exact PID kill only after validation, monitor DOWN, supervised replacement, permit release evidence |
| `hold_next_request` | channel; worker_id | rule installed, later held message has own evidence |
| `release_held_request` | channel; message_id | actual release/forward; not commit guarantee |
| `drop_next_reply` | channel; worker_id | rule installed, later explicit suppression; not simulated timeout |
| `transfer_authority` | authority; job_id, worker_id | reserve target attempt/permit, Store activation observed before dispatch; reject if unavailable |
| `dispatch_granted` | worker; job_id | actual dispatch of current admitted/granted attempt; reject if already dispatched or token changed |
| `reconcile` | worker; job_id | independent lookup, matching result resolves uncertainty; missing stays unresolved |
| `retry_authorized` | worker; job_id | after prior attempt terminates, create fresh admitted attempt with stable key/payload and explicit activation; no blind retry |
| `restart_sink` | sink / store alias | file profile: only acknowledged post-replacement quiescent barrier; actual DOWN, new incarnation, reopened validated state. Volatile profile: only quiescent barrier; state loss is observed and run blocks until reset |
| `run_scenario`, `cancel_scenario` | controller; scenario ID | starts one script; cancel stops future script steps, not rollback |
| `reset_lab` | controller; profile | warns/discards old capture, stops old tree, verifies clean baseline and new run ID |

For `transfer_authority`, reserve B and activate but do not implicitly send write; dispatch granted attempt as separate controller-driven step (manual `dispatch_granted` command or script). That enables the critical test where A is rejected before B has ever committed. `retry_authorized` is a deliberate new attempt, not a blind `unknown -> retry` transition. For an explicit retry of a terminal attempt, acquire a permit for a fresh attempt ID, activate the next epoch for the same scope, and dispatch the identical operation key/payload. If the selected worker still owns an active attempt, reject this command rather than double-allocate; explicit authority transfer to another admitted worker is separate and may coexist with the former attempt; ordinary duplicate delivery of an already sent envelope can also be exercised at the Channel/Store boundary in tests. Release the new permit only on its own terminal observation or DOWN. This preserves the distinction between operation identity, attempt identity and message identity. Controls are server-validated, scope-qualified, disabled while in incompatible states and never exposed for Tax.Self or fixtures. No arbitrary `:sys.replace_state`, code evaluation, PID string execution or global tracing controls. See [08](08-data-and-transport-contracts.md).

## 6. Required experiments and barriers

S02/S03 run with capacity 2 so both attempts can coexist without releasing a timed-out permit. S03 deliberately dispatches B with the same operation key and gets reuse evidence; a lookup on an admitted worker is read-only and does not itself silently terminate that attempt. A reconciles separately before permit release.

All scripts use asynchronous controller steps, explicit monitors/state probes, event IDs as evidence and deadlines. Do not use fixed sleeps as correctness assertions. UI reports step and expected vs observed evidence. Manual commands can reproduce the same sequence. One active script; conflicting manual mutations rejected except cancel/reset. Each scenario starts from fresh run or verified baseline. `cancel_scenario` does not undo effects or automatically resume/kill workers; expose remaining faults and offer reset. Controller handles reset by rejecting new commands, clearing timers/rules, stopping old RunSupervisor, waiting for DOWN, discarding old capture after confirmation, creating new run, starting processes, sampling baseline, then accepting controls. Old messages/commands rejected by run/attempt context.

| ID | Script | Required independent evidence |
|---|---|---|
| S01 | Clean submit -> admit -> activate A -> dispatch -> commit -> reply -> release | Store exactly one result, worker done after evidence, Pool empty, correlated message path |
| S02 | Hold A request -> suspend A -> activate B -> release A's held request **before B writes** -> dispatch B -> resume A | Store rejects old A; zero new effects before B; B one commit; A transitions to rejected on matching reply even if timeout moved it to unknown first; test both reply orders |
| S03 | Drop next reply -> A commit -> suppression -> A timeout -> activate B (fresh admitted attempt) -> dispatch B with same key/payload -> A reconciles | Store already committed before timeout; A unknown despite actual effect; B receives duplicate_reused and terminates; A resolves from independent lookup; both permits released; commit count unchanged |
| S04 | Reuse key with conflicting payload, wrong/future epoch, wrong attempt | Each rejected at proper boundary, Store state unchanged |
| S05 | Pause worker with real queued message -> sample -> resume -> crash during isolated attempt -> restart | Actual suspended status and mailbox sample; DOWN/replacement ID; permit cleanup only on real termination; no inferred external outcome |
| S06 | Capacity 1, surge queue, try resize below held, drain/release, increase capacity | Bound holds, pending queue bounded, visible rejection; no unexplained permit loss |
| S07 | Commit with synced file replacement -> stop at acknowledged quiescent barrier -> restart Store -> lookup -> duplicate write after valid activation if necessary | Same persisted effect and epoch at reopen, new process incarnation, no extra commit; contrast with volatile profile |
| S08 | Journal eviction/restart or unavailable probe while run alive -> reconnect/resnapshot | Explicit observation gap, old evidence not silently joined, actual work not rolled back; replay cannot imply missing observations |
| S09 | Reset while A paused / message held -> stale old command or reply | Old tree/monitors cleaned up, new run baseline, no old effect or command leaks |

Required laws are scoped executable checks: L1 capacity and unique held attempts; L2 activated epoch monotonic per scope; L3 no effect commit unless accepted token matches current activated authority at transition; L4 no more than one new committed result per run+operation key; L5 successful worker response requires matching commit/reused evidence; L6 conflicting payload cannot overwrite; L7 persistence survives supported acknowledged post-replacement owner restart. L3/L4 require transition/history checks or Store audit counters, not just a current-state predicate that counts unique keys. Test mutants removing exact-epoch check, dedup and file replacement acknowledgment boundary; fail the independent tests. Law panel shows observed check result and scope, never formal proof of all executions.


## 7. Integration clarifications

All lab modules are new at the target baseline. Implement source markers, explicit graph ports, event metadata and widget bindings as each owner lands. The controller owns shared RunContext, not any LiveView; no browser task starts long-lived work. The initial lab is ready only after startup baseline is independently sampled; if auto-start is enabled in local dev, create one fresh run after readiness handshake, never on browser mount. Test default disabled except fixtures. The shared sampler is not authority and survives lab reset; its Lab subscription stops on run replacement. The root supervisor's legacy resources remain intact.

Command bounds: submit payload <=64 UTF-8 bytes, job IDs <=64 safe characters, surge <=8, capacity 1–4, hold queue <=8, total distinct jobs/effects <=32, one active script, finite 5s manual reply timeout (explicit short test deadline), 10s step/60s script deadline. Actual limits and remaining capacity visible; use bounded ingress, reject when queues full. Use run-scoped IDs and store record version; reset old scope before new ready. UI requests use [08](08-data-and-transport-contracts.md); real control widgets UI29–36 and UI45 in [05](05-widget-contracts.md). Source links and reverse associations include actual controller handler, StoreLogic guard, channel forwarding point, owner snapshot and independent test. Commands rejected by capability are not evidence of domain rejection; domain rejection at Store has its own record.

All scenarios are deterministic barrier-driven **tests of actual processes**, not deterministic replay of the scheduler. Expose script progress and independent barrier results; manual reproduction uses the same typed commands. Record actual timestamps, evidence refs and limits. When loss occurs, preserve honest uncertainty and allow explicit reset; no automatic repair or promise of exactly-once external effect.
