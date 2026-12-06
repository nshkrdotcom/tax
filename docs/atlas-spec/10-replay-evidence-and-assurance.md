# 10 — Observational replay, evidence and scoped assurance

## One selected frame, no reconstructed global truth

Topology is declared; model/fixture hypothetical; actual report or independent sample scoped to an observer and time. Even when every probe succeeds, the frame is not an atomic VM snapshot. Replay reconstructs retained observations only, never rewinds BEAM or claims a full consistent historical cut. Self is live-only initially; no full VM historical timeline. Static code and topology available in all modes, clearly historical revision when pinned.

```text
actual owner post-state ----+        baseline + accepted ordered records
independent sample -------->+------> pure reducer ------------------+
controller assertions -----+             |                         |
                                         v                         v
                                    live frame             replay frame(pos)
                                         +---------+---------------+
                                                   v
                                graph / timeline / source / evidence / laws
```

## Pure reducer

Proposed `Tax.Core.FrameReducer.initial(baseline)`, `apply_record(state, record)`, `frame_at(baseline, prefix, pos)`, `Tax.Core.InspectionFrame.project(state, descriptor, view)`. No I/O or process handle. Validate VM/run/epoch/revision, subject, incarnation and per-producer sequence. Use full normalized owner post-state for subject only; separate independent sample record (timestamp/version) instead of overwriting owner state. Reject earlier local sequence for current state; record historical old-incarnation evidence if valid, never patch new incarnation. Incarnation replacement clears current state, phase and metric series until new evidence. Retain last-known data only with stale timestamp, not current claim. Known scoped missing report invalidates affected fields until trustworthy resnapshot; unscoped gap marks all potentially affected values unknown. Resnapshot restores current values, never earlier continuity. Command request/acceptance does not patch domain state; owner post-state or probe does. Compare matching scope/job/attempt/epoch/record version only. Conflicting evidence marked uncertain and both shown; unrelated sample times not simultaneous divergence. No generic JSON patches/out-of-order reconciliation engine.

For `frame_at`, fold only through chosen capture position. Evidence and causal arrows use records at/before cursor; a future result cannot appear in an earlier inspector, metric, law or phase. Baseline pos0 independently sampled at reset. Metric value only if retained observation exists at cursor or explicit last-known timestamp with stale reason; never interpolate. Separate head/retention metadata may show newer head for navigation, but never leak its domain evidence. Quality records gap/cap/invalid source; `consistent_cut:false`. Unit tests direct fold == replay path, no future evidence, wrong run, wrong incarnation, missing parents and state unknown/restoration, same physical aliases. No automatic fallback to illustrative frames during outage.

## Journal, gap and retention

Keep legacy `Journal.read/2` ring and Observe.emit/6, same-mechanism parents, existing manifest/archive behavior. New lab scope may share owner with separate capture storage; accepted earlier parent same VM/run/epoch/revision may cross roles. Collector seq display order, not global causal order. Explicit missing refs not guessed. One active capture baseline+prefix (512 records / 4 MiB; stop recording on first cap). Live work continues; live read and independent samples can continue after cap; timeline ends at retained prefix, disable seek beyond, show `capture limit reached` and gap. Do not silently evict baseline or shift pinned event. Journal restart: new epoch, old capture unavailable, old pins show lost, no silent join; if Lab run remains valid, start fresh observational baseline with discontinuity. If runtime invalid, block and show reason. Reset stops/discards old capture only after confirmation and optional export. Legacy eviction does not erase new capture; test independent caps. Capture export returns JSON current context/baseline/records/quality/source references, bounded, explicit manual download. No arbitrary disk path, no persistent trace backend or multi-run viewer. Legacy `scripts/evidence_store.py` stays single mechanism format; don't pass composite export into legacy archive.

## Live vs pinned context

Live follow shows head; manual select pins exact run+epoch+event/pos; updated head only changes badge. Return to Live explicitly selects latest actual frame, reconciles current incarnation. Back/forward retains cursor, no mutation. Reconnect fresh scope and read status if still retained; lost old command is unknown, no resend. Replay play/pause merely display speed (0.5/1/2x optionally), not suspension or control of real process. Seek, scrub, zoom, selection never mutate runtime. Replay commands disabled server and client; same selected frame drives every panel. Self history outside Lab not retained as composite; cross-link from lab replay shows static source and unavailable self runtime evidence, no live-head substitution.

## Epistemic inspector and laws

For selected subject/event show: (1) actual observation and observer/source/time/scope; (2) local belief; (3) independent boundary evidence (matching job/attempt/epoch) and assumptions; (4) known/unknown/possible alternative, allowed next action. A timeout means no observed reply; an explicit Channel suppression proves actual selected reply drop, not necessarily write absence. Store effect sampled proves result at sampled version, not Worker knowledge. Empty lookup shows absence at that sampled point, not proof pending request cannot commit. `DOWN` proves process termination at monitor, not authority revocation. Store activates token only on actual enforcement boundary. An observed command rejection may be desired experiment result; no guarantee all histories valid.

| Check | Method | Scope |
|---|---|---|
| L1 capacity + unique held attempts | independent Pool state predicate and transition tests | current matching incarnation; no inferred release on timeout |
| L2 epoch monotonic | owner activation history / persistent versions | per run/scope, gap means unknown |
| L3 exact authority match at commit | check actual transition context + independent Store state/counters, mutant test | run/scope/epoch/owner/attempt at acceptance |
| L4 <=1 new effect per operation key | independent commit counter/history and dedup records | run+operation, don't just count unique keys in map |
| L5 successful worker requires matching evidence | transition/history check on actual correlated reply or lookup | exact attempt/scope/key/payload/version |
| L6 conflicting payload cannot overwrite | independent before/after record and rejection | same run/key |
| L7 supported restart persistence | acknowledged replacement, quiescent stop, independent file read + new Store sample | supported local file profile only; no power-loss claim |

Report status `not_evaluated`, `unknown`, `passed`, `violated`, `not_applicable`, method/assumptions/scope and evidence refs. No absence-of-violation pass; incomplete history affects checks. Keep original 17 catalog laws and bounded model semantics unchanged. Explain model-vs-real comparison separately: `Run` command outcome, owner sample status, comparison, event ID and gap. Formal experiments source-only; no general certification. Seed mutants removing exact guard, dedup, reply validation, capacity or file ack boundary and ensure independent tests fail. See [12](12-acceptance-and-validation.md).
