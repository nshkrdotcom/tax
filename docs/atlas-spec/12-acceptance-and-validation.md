# 12 — Acceptance and validation

## Release gate matrix

A fixture is not live evidence, an emitted label is not independent effect evidence, an observed pass is not universal proof. Record environment, commit, catalog/descriptor revisions, exact run and limits. All gates below required for declared complete release.

| Gate | Demonstration | Tests/evidence |
|---|---|---|
| A01 | All 14 legacy cards, 19 scenarios, model/illustrative/real/observe, input/check/discovery/export and old lifecycle preserved | existing ExUnit + scripts, direct-file preview and real endpoint |
| A02 | All subsystems, typed graph, ports, source association, alias physical counts, every first-party file accounted for; invalid refs/cycles/duplicate IDs rejected | graph/schema verifier, deterministic generation, coverage manifest tests |
| A03 | System→circuit→interior→detail, cross-edge/neighbor/backlinks, search, deep links, history, spotlight, camera, timeline and every widget has meaningful state | fixture UX review first, real browser repeat; all modes explicit; no unbound controls |
| A04 | Detected SSH origin becomes HTTPS; exact pinned code ranges verified, both directions, source refs for events/guards/actions/widgets; dirty/missing/unsupported no misleading link | source normalization/anchor tests; browser click/href and manual remote check after publication |
| A05 | Live overview and Self: actual named services/children, unique physical identities, static vs process distinction, aggregate and sample freshness | actual BEAM probes and two-client UI; no fake PID or state |
| A06 | Versioned frame, adapter, typed events and independent sample; normalized bounded fields and correct scope/producer/observer | fixture fold and live owner tests, invalid ref and out-of-order samples |
| A07 | S01–S06 real lab: clean job, stale A before B writes, lost reply + dedup, conflicts, pause/crash, capacity | independent Store/Pool probes, monitor and actual channel barrier tests |
| A08 | Actual typed commands and faults, UI request/acceptance/observed status; true send/receive/drop vs timeout | command capability tests, explicit suppression and fault rule applied evidence |
| A09 | Deterministic retained-prefix replay and export, no future data, cap/epoch/gap/identity/stale pins explicit, S08 | fold equality, cap/restart and actual UI replay; export bounds |
| A10 | Bounded metrics and physical alias aggregation, no Self sample feedback; actual unit, age, gaps | sampler timeout/replacement/concurrency tests; heartbeat disabled no journal head increase |
| A11 | Push coalesced; live/replay selected frame synchronized, no stale stream or missing capture confusion | slow browser, disconnect/reconnect, missed rendering vs capture loss, actual two clients |
| A12 | S09 reset and run independent of browsers; legacy disposable lifecycle preserved; stale commands/replies rejected | barrier scripts, close/tab/nav/reconnect, reset race and conflicting script controls |
| A13 | S07 synced-file acknowledged quiescent restart preserves exact records/version/effects/epoch, new incarnation; volatile loss honest | actual temp file read/replace/reopen, supported host FS; failures/ambiguous block |
| A14 | Scoped laws and evidence/knowledge panel; independent mutation tests catch exact-epoch, dedup, evidence validation, capacity, storage ack | owner snapshots/counters and negative-control mutants, no proof claim |
| A15 | Desktop 1440, 1024, 390 and 200% zoom, keyboard/AT/reduced motion, no overflow/traps, stable source/camera/focus/drag | real screenshots + manual visual/assistive tech listening + Playwright |
| A16 | Deterministic generated graph, source, preview and catalog; actual codebase coverage and no false live source | two-pass regen, integrity, offline file:// no live controls, all widget coverage dispositions |
| A17 | Actual local release suite green, unchanged lock unless justified, clean diff and recorded blockers | named toolchain, command logs, no gate silently skipped |

## Independent scenario and negative tests

Implement the S01–S09 script/barrier matrix in [09](09-live-lab-runtime.md) as ExUnit integration tests using actual owner processes, independent snapshots, monitored lifecycle and bounded eventual probes. No fixed sleeps as correctness assertions. Run at most one script; isolate test directories/run namespace; cleanup tree/tasks/rules/monitors and storage. Additional negative cases:

- Exact epoch: activate B before B's write, issue A epoch1, independent commit count remains zero; future epoch, wrong owner/attempt/scope/run reject; remove exact guard or substitute high-water guard, test must fail. Duplicate authorized identical payload returns original; conflicting payload cannot overwrite; mutant commits twice must fail independent counter/history test.
- Worker: actual timeout may coexist with committed effect; both orders of timeout and late definitive reply (success/reject) tested, old attempt ignored, no double release. Pause/suspension not protocol phase, timeout not permit release. Replacement cannot release old or another permit. Wrong scope/payload result cannot mark done. Remove matching reply validation mutant; test fails.
- Pool: capacity and exact owned held set independently observed; rejected shrink below held, monitor cleanup exact incarnation, duplicate release idempotent. Capacity mutant fails. Load/queue caps enforced; real pending and rejected counts visible.
- File persistence: check write/sync/close/rename errors, no acknowledged success before replacement. Inject failures deterministically, don't claim simulated errors demonstrate OS crash atomicity. Mutant acknowledging early fails. Actual supported local FS acknowledged barrier restart; independent content and Store snapshot match exact file/version/run/epoch/result/commit count; wrong/missing/malformed file blocks, never reinitialize old namespace. Volatile restart loses records and blocks. Unexpected in-flight Store loss causes unknown, no automatic resend, no false rejection. Pool/Channel/Controller failure invalidates run; only expected worker/quiescent Store restart supported.
- Capture: legacy ring eviction does not erase Lab prefix, cap stops historical recording without stopping actual work; new epoch after real Journal restart, old capture unavailable; stale old incarnation report cannot patch replacement. Unknown after gap, fresh resnapshot not retroactive continuity; missing foreign parents explicitly missing, correct earlier same-run cross-role accepted. Replay at before commit must not show future result or law, metric series gap on restart; export context and caps.
- Scope/security: invalid command name, args, target, capability, stale descriptor/run/incarnation, replay/fixture, malformed or unbounded inputs, browser PID or path ignored/rejected; no domain mutation. Local-only controls; no generic evaluator or remote access. Pending click no auto resend; status missing unknown. Run independent from browser; one script guard; reset old scope cannot touch new run.
- Source: normalization examples and invalid host/userinfo, exact line range from same committed blob, source changed/untracked/missing/dirty, unsupported origin, detached HEAD, worktree, no Git, reverse associations on all node/edge/control/law/event anchors. Test source and renderer escaping. Generated output semantic hashes stable across location metadata. Source links pinned to actual revision, no hardcoded proposed main.
- Widget/transport: real two-client same run, close one mid script, second continues; replay pin and scroll/camera/selection stable under push; wrong stream after reconnect ignored, source page responses correlated; stale quality explicitly shown, command no auto resend. Slow client bounded queue and trace page; one pending flush. No source/fixture fallback during live failure.

## Manual walkthrough (must use actual running system)

1. Open `/`, inspect whole system, compare mapped count with VM aggregate; choose supervision, open Ledger then switch alias and verify same physical identity. Navigate to core admission via edge, open actual GitHub permalink, reverse lookup to owner and guard. Navigate back; old model routes remain usable.
2. Open Lab circuit, inspect Pool and Store atomic bracket, drill Worker A, navigate Channel via port, back to A camera. Submit clean job; see actual state/edge/command outcome and independent evidence. In a fresh run, execute S03 lost-reply; inspect local unknown vs Store committed, B duplicate result and unchanged commit count. Scrub to before commit, absence of future result; live head continues; return live explicitly. Run S02, prove stale A rejected before B writes.
3. Resize, surge, pause/resume/crash, see real mailbox/capacity/incarnation; run S07 and compare persisted state; S08 gap and S09 reset old request. Disconnect/refresh during actual script, two-client observes; command status reconciles no reissue. Replay/fixture controls disabled. Export bounded capture. Verify source links from command, actual observed event, guard, law and widget.
4. Review each of UI01–45 in [05](05-widget-contracts.md) on applicable surface: identity, structure, behavior, communication, resources, correctness, evidence, implementation, controls; explicitly mark N/A. No empty unsupported tabs. Capture desktop/tablet/phone screenshots and short interaction recording for visual review. Screen-reader listening for graph alternative, focus, commands and announcements; keyboard without pointer, 200% zoom and reduced motion. Compare same legacy workbench. Record measured latency/queue/overhead, tune limits only with evidence.

## Host commands (existing + proposed gates)

On actual checkout with compatible Elixir 1.20.x/OTP (baseline verified 1.20.5/29), Hex/Rebar, unchanged lock, Python and Playwright Chromium. Resolve test deps separately; use dev for endpoint/docs. Existing check scripts named below are already in baseline; `check_atlas*` and new focused ExUnit files are deliverables, not existing scripts. Stop server for scripts owning port 4000. No public bind.

```sh
mix local.hex --force
mix local.rebar --force
mix setup
MIX_ENV=test mix deps.get
mix format --check-formatted
mix compile --warnings-as-errors
MIX_ENV=test mix compile --warnings-as-errors
mix check
mix docs --warnings-as-errors
mix assets.build
python3 scripts/regenerate.py --check
python3 scripts/check_source.py
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
python3 scripts/check_preview_parity.py
python3 scripts/check_evidence.py
python3 scripts/check_cli.py
python3 scripts/check_preview.py
python3 scripts/check_renderer.py
python3 scripts/check_workbench.py
python3 scripts/check_atlas.py
# separately start the loopback development endpoint
mix phx.server
# in another terminal while endpoint runs
python3 scripts/check_live.py
python3 scripts/check_live_interactions.py
python3 scripts/check_atlas_live.py
# stop endpoint first: lifecycle scripts own port 4000
python3 scripts/check_live_restart.py
python3 scripts/check_live_lifecycle.py
python3 scripts/check_atlas_lifecycle.py
git diff --check
```

After changes run `mix format` then deterministic `python3 scripts/regenerate.py` before `--check`. Use `python3 -m pip install -r scripts/requirements-dev.txt` and `python3 -m playwright install chromium` if needed; `--chromium /path/to/chromium` selects an installed executable. `mix check` includes formatting, compile, ExUnit, strict Credo and Dialyzer in test env. Do not claim external CI, remote publication or unsupported FS tested without evidence. Baseline Mix absent in review environment; release requires actual host execution.

## Report template

```text
Commit / catalog revision / descriptor revision:
Elixir / OTP / Python / browser / OS + filesystem:
Gap IDs + gate IDs:
Test command and exact status/output reference:
Actual run/epoch/incarnation + independent assertion:
Visual review (desktop/tablet/phone/AT):
Measured limits / overhead / warnings:
Pending/failed/unsupported checks and rationale:
```
