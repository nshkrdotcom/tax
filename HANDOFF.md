# Tax local application closeout — maintainer handoff

## Start from your committed tree

You have already applied and committed `tax.zip` on top of the supplied clean
baseline `8a3cc32c8f3e33aff49eece19581fcc318c617bc`. Your commit SHA is yours.
Do not reapply the archive, start a new feature round, or use CI for this
acceptance. Finish the local gates below, debug actual failures, and amend or
commit the local fixes and regenerated artifacts as needed.

The incoming checkpoint reports 23 ExUnit checks, strict Credo, Dialyzer,
ExDoc, and two real Chromium smoke scripts passed on Elixir 1.20.5 / OTP 29.
Those results apply to the baseline, not this updated tree. The earlier
05d8f51 continuation's original handoff and design history are available in
Git; current instructions here supersede its first-run claims.

The closeout environment had Python, Node, Chromium and Playwright, but no
Elixir, Erlang or Mix. This means the formatter, compilation, BEAM tests,
Credo, Dialyzer, ExDoc, actual asset bundling, real CLI and real Phoenix gates
**were not run**. The Elixir edits were manually laid out; a real formatter
may change them. Do not treat the browser content fallback as a live result.
No dependency was added or resolved, no law was changed, and no CI was added
or run. The existing tracked workflow file is retained byte-for-byte solely
because this is a complete source snapshot.

## First local commands

From the committed tree, verify the inventory before changing source:

```sh
git status --short
git log -2 --oneline
elixir --version
python3 scripts/check_source.py
mix local.hex --force
mix local.rebar --force
mix setup
MIX_ENV=test mix deps.get
git diff --exit-code -- mix.lock
python3 -m pip install -r scripts/requirements-dev.txt
python3 -m playwright install chromium
mix format --check-formatted
```

Expected: clean tree; your commit followed by the baseline; Elixir 1.20.5 /
OTP 29 (OTP 28 also compatible); exact source inventory; dev assets built;
test deps resolved without lock drift. If the formatter reports changes, run
`mix format` first and then regenerate exact line anchors and source index:

```sh
mix format
python3 scripts/build_catalog.py
python3 scripts/discovery.py --output priv/catalog/discovery.json
python3 scripts/build_preview.py
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
```

Expected: 14 mechanisms, 19 scenarios, 17 laws, 30 exact anchors, valid schema
and lexical source references. Run the commands even if no formatter change
was needed; generators should be deterministic. Do not hand-edit generated
records. Use `git diff` to review changes. Regenerate the source inventory
with `python3 scripts/check_source.py --write` after your changes and commits.

Run individual BEAM gates first so failures are attributable:

```sh
mix format --check-formatted
mix compile --warnings-as-errors
MIX_ENV=test mix compile --warnings-as-errors
mix test test/tax_web/workbench_lifecycle_test.exs --trace
mix test test/tax/application_acceptance_test.exs --trace
mix test test/tax_web/workbench_live_test.exs --trace
mix test
MIX_ENV=test mix credo --strict
MIX_ENV=test mix dialyzer
mix check
mix docs --warnings-as-errors
mix assets.build
```

Expected: zero failures/warnings, `mix check` uses test environment without
setting it explicitly, ExDoc builds in dev, assets app.js/app.css present.
The explicit test environment for Dialyzer and Credo matches the test graph;
if `MIX_ENV` is already exported as dev, unset it before testing default alias
selection. Never change the lock just to get a passing result. Run the pure
catalog/evidence/offline gates:

```sh
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
python3 scripts/check_evidence.py
node --check assets/js/workbench.mjs
node --input-type=module --check < assets/js/app.js
python3 scripts/check_preview.py
python3 scripts/check_workbench.py
python3 scripts/check_cli.py
```

Expected: valid references, archive negative tests, no module syntax errors,
14-card shared renderer smoke, direct `file://` preview success, and real Mix
CLI boundary/export tests. Set `TAX_CHROMIUM` to the installed Chromium path
when needed. Only if local policy blocks `file://`, the explicit
`TAX_PREVIEW_CONTENT=1` fallback exercises content (not direct file loading).

Start `mix phx.server` in one terminal, then in a separate terminal:

```sh
python3 scripts/check_live.py
```

Expected: real Phoenix endpoint, assets, all routes/cards, actual state and
lenses, seven adapters, two clients, self-samples, inputs, discovery, keyboard
and reconnect. Stop the server with Ctrl+C before the next tests; port 4000
must be free. These scripts start/stop their own real dev server:

```sh
python3 scripts/check_live_restart.py
python3 scripts/check_live_lifecycle.py
```

Expected: both pass; the latter synchronizes on an actual accepted event
barrier and checks worker children, not on a production sleep or synthetic
browser state. Logs are dumped on failure. Use the following matrix to
isolate any actual failure; all commands run from repository root.

## Lifecycle acceptance matrix

**Status vocabulary:** verified = executed here with passing result;
implemented with verification pending = code and runnable checks delivered,
but BEAM/real browser or manual gate not executed here; open = acceptance
requires a named manual/environment check. No live case is marked verified
on the strength of a preview.

| Case and status | Code and test | What ran here; first host command and expected result |
|---|---|---|
| Disconnect/reconnect — implemented with verification pending | `lib/tax_web/live/workbench_live.ex` (`refresh` reply, session ID), `lib/tax/runtime/run_worker.ex` (owner/worker monitors), `assets/js/app.js` and `workbench.mjs` (freshness), `scripts/check_live_lifecycle.py` reconnect/remount; `test/tax_web/workbench_lifecycle_test.exs` abrupt owner death | Synthetic renderer reconnect freshness and disabling passed in `check_workbench.py`; real gate unrun. `mix test test/tax_web/workbench_lifecycle_test.exs --trace` then `python3 scripts/check_live_lifecycle.py` (port free). While held, socket close disables action controls; a surviving hook waits for actual refresh reply (script holds it if sent) and reconciles run ID/status; remount has no inherited manifest. Explicit reload of another held run, bounded old worker/linked child cleanup, new run completes. |
| Cancel — implemented with verification pending | `WorkbenchLive.cancel_work`, ref-matched `handle_info`, `RunWorker`, `Run.finish`; `workbench_lifecycle_test.exs` cancel/late result/DOWN/deadline; `check_live_lifecycle.py` cancel/export | No BEAM/live execution. `mix test test/tax_web/workbench_lifecycle_test.exs --trace`; then real lifecycle script. Held worker dies, terminal `cancelled` exactly once, no active slot, gap true; late messages do not mutate terminal or newer run. Export retains partial event and no rollback claim. |
| Timeout — implemented with verification pending | `WorkbenchLive.handle_info({:run_timeout, ref}, ...)`, timer cancellation, `RunWorker`; same unit test deadline-before-result/result-before-deadline; live lifecycle held 10 seconds | No BEAM/live execution. `mix test test/tax_web/workbench_lifecycle_test.exs --trace`; then real lifecycle script. Deadline failure once, worker/children zero, released busy slot, next run completes. Real deadline remains 10s; unit ordering injects only ref-qualified messages. |
| Journal restart — implemented with verification pending | `runtime/{journal,observe,run}.ex`, `WorkbenchLive.refresh`, `workbench.mjs` epoch pin and manifest; `check_live_restart.py` and active restart in `check_live_lifecycle.py`; `workbench_extension_test.exs` unavailable/replaced epoch | Synthetic epoch/unavailable/pin checks passed; real BEAM unrun. `mix test test/tax/workbench_extension_test.exs --trace`; then `python3 scripts/check_live_restart.py` and `python3 scripts/check_live_lifecycle.py`. Stop real supervised journal mid-run after pin; show unavailable, new epoch, old pin missing, gap latched, missing-parent warning, eventual completed command distinct from incomplete observations. |
| Navigation/stale result — implemented with verification pending | `WorkbenchLive.choose_session`, task refs/timers, projection session ID; `workbench_lifecycle_test.exs` scenario replacement and stale messages; `check_live_lifecycle.py` scenario/card while held | Offline navigation passed; active real test unrun. `mix test test/tax_web/workbench_lifecycle_test.exs --trace`; then lifecycle script. Old task cleanup and no manifest in new selection; old ref cannot change the new session or new run. |

## Application acceptance matrix

| Workflow and status | Code and test | What ran here; first host command and expected result |
|---|---|---|
| Clean local start — implemented with verification pending | `mix.exs` setup and `cli/0` preferred test env, `config/dev.exs` explicit server startup, endpoint/layout, `README.md`, `guides/01_start.md`; `check_live.py` asset requests and rendered logo | Lock matched baseline byte-for-byte; no BEAM. `mix setup` then `MIX_ENV=test mix deps.get`, `mix check`, `mix phx.server`, `python3 scripts/check_live.py`. JS/CSS/logo served on loopback; normal CLI does not bind HTTP port; no npm/database. |
| Explore and model — implemented with verification pending | Existing `core/{model,session,explorer,projection}.ex`, renderer lenses and inspector, catalog; `core_test.exs`, `catalog_test.exs`, `workbench_live_test.exs` clamps, `check_live.py` all 14 direct/nav routes, source, law, model check, actual sequence/quorum | Catalog verified and 14-card offline checks passed; actual model/lens and route gate unrun. `mix test test/tax/core_test.exs test/tax/catalog_test.exs test/tax_web/workbench_live_test.exs --trace`; then live smoke. 14 cards accessible via route and nav; seek 0..last; inspector independent; law values not inferred; admission bounded pass; quorum state/member selection from actual model. |
| Custom input — implemented with verification pending | `core/inputs.ex`, `Session.configure`, `WorkbenchLive.configure`, `tax.run.ex`, finite editor (invalid draft warning); `application_acceptance_test.exs`, `workbench_extension_test.exs`, `workbench_live_test.exs`, `check_cli.py`, `check_live.py` | Python/JS syntax only; no real inputs. `mix test test/tax/application_acceptance_test.exs test/tax/workbench_extension_test.exs test/tax_web/workbench_live_test.exs --trace`; then `python3 scripts/check_cli.py`, live smoke. Capacity 1 and 4, actions 1 and 16 accepted; out-of-range, empty, 17, invalid key/op/extra rejected; accepted session unchanged. UI and CLI export same normalized manifest actions and probe counts. |
| Real runs — implemented with verification pending | `runtime/{experiments,run,run_worker,ledger,delivery}.ex`, LiveView lifecycle, `tax.run.ex`; `runtime_test.exs`, `workbench_extension_test.exs`, `application_acceptance_test.exs`, `check_live.py`, lifecycle saturation | No BEAM. `mix test test/tax/runtime_test.exs test/tax/workbench_extension_test.exs test/tax/application_acceptance_test.exs --trace`; then live smoke and lifecycle script. All seven succeed normally with scoped IDs; admission/genserver/delivery independently query owners at barriers, deliberate mismatch and missing evidence distinct. Other adapters' actual calculation, child identity, registry lookup and subscriber receive are scoped local predicates, not universal conformance. Saturate 16 task slots, see one capacity failure, drain and rerun. |
| Observe and inspect — implemented with verification pending | `runtime/{journal,observe,run}.ex`, `WorkbenchLive.sample/refresh`, projection and renderer pin/follow; runtime and extension tests, `application_acceptance_test.exs` captured-ID eviction, `check_live.py`, lifecycle and restart scripts | Offline synthetic pin/epoch/eviction/connection and warning checks passed. `mix test test/tax/runtime_test.exs test/tax/workbench_extension_test.exs test/tax/application_acceptance_test.exs --trace`; then live smoke and lifecycle. Two sessions share heartbeat, mailbox and journal self-samples are actual; explicit causal refs/missing parents and no substitution. Epoch loss and same-epoch eviction latch manifest gap even in model mode. |
| Export and reopen — implemented with verification pending | `Run.note_observation`, `Projection.run_observation`, `workbench.mjs` export, `tax.run.ex`, `scripts/evidence_store.py`, `check_evidence.py`, `check_cli.py`, `check_live.py`, `check_live_lifecycle.py` | Archive pure checks passed: exact reopen, duplicate, foreign run, corrupt digest, false no-gap rejection, cancelled/lost export shapes. Real CLI/download unrun. `python3 scripts/check_cli.py`; then live smoke and lifecycle. Export from model or run mode is scoped to manifest; cancellation/deadline/loss archive imports and reopens original IDs and evidence, no completeness claim; duplicate output rejected without overwrite, corrupt input rejected, failed CLI returns nonzero. |
| Discovery shipped scope — implemented with verification pending | `knowledge/discovery.ex`, compiled `priv/catalog/discovery.json`, renderer source/candidate/review, `WorkbenchLive.review`; `check_discovery.py`, `application_acceptance_test.exs`, `workbench_live_test.exs`, `check_live.py` | Generated index/reference/invalidation verifier passed; lexical synthetic benchmark 4 TP / 2 FP / 1 FN, 66.7% precision and 80% recall; not production accuracy. `mix test test/tax/application_acceptance_test.exs test/tax_web/workbench_live_test.exs --trace`; then live smoke. Exact excerpts, lexical labels, decisions accepted/refined/rejected, refinement requires note, obsolete revision rejected, fresh session has no review. No semantic promotion. |
| Offline parity — implemented with verification pending | `scripts/build_preview.py`, shared `workbench.mjs`, `app.css`, `preview/index.html`, `check_preview.py`, `check_workbench.py` | Both Chromium content tests passed (including 390 px/200%, keyboard, reduced motion, fixture pin/eviction/restart/freshness). Direct `file://` attempt blocked by administrator policy, not app error; direct-file gate open. `python3 scripts/check_workbench.py` without fallback on host. Expected actual file loads self-contained, labels `OFFLINE PREVIEW`, runtime actions disabled; same renderer behavior and no BEAM claims. |
| Documentation and packaging — implemented with verification pending | `README.md`, `guides/{01_start,05_evidence,09_operations,11_validation}.md`, `CHANGELOG.md`, `mix.exs` package inventory, `scripts/check_source.py`, `MANIFEST.json`; archive/extraction verification | Local archive CRC, extracted inventory and byte equality verified; lock unchanged, generated sources refreshed. ExDoc unrun. `python3 scripts/check_source.py` then `mix docs --warnings-as-errors`. Expected all source/docs/tests/dotfiles including lock present, no deps/build/git/local evidence; links and ExDoc clean. Reformat and regenerate if host checks change any anchored code. |

## Accessibility acceptance

| Case and status | Code/test and first host step; expected |
|---|---|
| Desktop and 390px / 200% / long labels — implemented with verification pending | `assets/css/app.css`, `workbench.mjs`; `check_preview.py`, `check_workbench.py`, `check_live.py`. Offline content passed at 390px/200% and normal desktop. `python3 scripts/check_live.py` against dev endpoint; document not horizontally clipped, graph/tables intentionally internally scrollable. Review live desktop at 200%, long labels and manifest tables. |
| Keyboard, visible focus, selected/disabled states — implemented with verification pending | `workbench.mjs` semantic focus identity, nav/lens/scenario/graph/timeline selected state, lost row focus fallback, skip link, disconnected gate, `app.css` visible focus and contrast. Offline keyboard/selection/focus and synthetic disabled assertions passed. `python3 scripts/check_live.py` and lifecycle script; keyboard navigation/run/scenario/graph/timeline, source link focus survives actual poll, stale controls disabled. |
| Reduced motion — implemented with verification pending | CSS media query plus renderer disables autoplay; offline reduced motion passed. `python3 scripts/check_live.py`; mobile reduced-motion context must disable autoplay, no animated edge. |
| Announcements and manual assistive review — open | Persistent `role=status` regions in renderer; offline text assertion passed. `python3 scripts/check_live.py` checks computed Chromium AX roles; real AX gate and screen-reader review unrun. On actual Phoenix desktop and 390px/200%, Tab/Shift+Tab through all controls; verify focus visible, selected names/states, contrast, no clipping, status and gap warnings announced without every poll repeating unchanged content. Use a local screen reader if available. Record tool/version/results or why unavailable. No WCAG conformance claim. |

## Exact diagnostic notes and remaining decisions

1. **Build/format first.** `mix format` was unavailable here. The catalog
   verifiers validate exact delivered bytes, not formatting. On first compile
   inspect `RunWorker` task ownership, `Run.note_observation` map shapes,
   `Observe` telemetry callback/capture accounting and `WorkbenchLive` return
   tuple for `refresh`. `mix check` uses the Mix `cli/0` preferred environment;
   confirm no globally exported MIX_ENV overrides it. If Credo or Dialyzer
   identifies complexity/typing issues, fix those rather than suppress tests.
   Recompile both dev and test; regenerate anchors/index/preview after format.
2. **Endpoint startup.** Dev config no longer forces a server for every CLI
   app.start. `mix phx.server` requests endpoint serving explicitly. The
   stdin fixture uses `mix run --no-start --no-halt scripts/live_fixture.exs`,
   sets the endpoint's server flag before starting the application, and uses
   the actual Task.Supervisor and Journal. If readiness fails, inspect log
   for port 4000 already in use, stale deps, Esbuild watcher errors, or
   endpoint config. Run `mix assets.setup` and `mix assets.build`. Do not
   replace the real endpoint with a mock.
3. **Task ordering.** New run workers are still Task.Supervisor tasks, with a
   small independent watcher monitoring both worker and owning view; it exits
   when either dies and kills a surviving worker on owner death. Nested task
   adapter is linked to its caller. `Task.shutdown` is invoked by owner;
   terminal outcome is chosen by the first matching ref handler, not by
   later queued messages. Use lifecycle ExUnit `--trace` to inspect result,
   DOWN and deadline ordering; check monitor cleanup and supervisor child
   counts. Abrupt owner death test includes a linked isolated ledger. If
   saturation reports a different exception, inspect actual async_nolink
   failure shape on pinned Elixir; do not hide real capacity failure.
4. **Live socket.** Browser hook waits for an explicit refresh reply before
   accepting ordinary pushed state after reconnect; a newly mounted hook gets
   its own initial payload and live ID. In the active lifecycle script the
   socket proxy forwards actual Phoenix messages and, when a refresh is sent,
   temporarily holds only its reply. If the pinned LiveView wire shape or
   Playwright route API differs, inspect actual frames and hook callbacks;
   verify both surviving/replaced cases and retain the bounded assertions.
   Disconnect by itself is not cancellation. If a prior view still exists
   after a reload, the 10s deadline is a final bound; the owner monitor covers
   abrupt death. A new session never inherits its old busy slot.
5. **Real barrier.** `scripts/live_fixture.exs` uses `ARM admission`, then
   `TAX_BARRIER run_id event_id` after an actual accepted append. `RELEASE`
   resumes the emitting worker, `STATUS` reports worker and supervised child
   liveness, `STOP`/`START` replace the real journal, `EVICT` appends 256 real
   records, `SATURATE`/`DRAIN` hold/release supervised slots. They are stdin
   only and not production commands or endpoints. If barrier readiness fails,
   inspect `TAX_ARMED`, `TAX_BARRIER`, `TAX_STATUS` in dumped log and the
   `:telemetry` handler. Ensure `demo_tick` heartbeat has `shared-ledger` ID
   and cannot claim admission barrier. No production artificial sleep added.
6. **Evidence.** `run_observation` is separate from the display's shared
   observation window. The capture stores bounded accepted identities, not
   duplicate event bodies, and filters by mechanism/run (pulse emits for two
   cards). `Run.note_observation` latches loss from previous retained IDs,
   capture IDs, missing parent refs or epoch. A completed result remains
   completed with a gap. Compare exported `manifest.capture.event_ids`,
   `observation.events`, `start_epoch`, `end_epoch`, `missing_parents` when
   diagnosing gaps. Browser export reflects latest published retained window,
   not an atomic global snapshot at file download time. Archive rejects
   detectable contradictions but does not certify truth or completeness.
7. **UI/a11y.** Test raw hook state in browser console when stuck. Focus uses
   semantic identity including epoch-qualified event ID, not row index;
   vanished/disabled control falls back to execution heading. Live region
   containers are kept inside ignored hook root but outside redrawn surface.
   Check actual screen-reader focus/announcements and contrast; do not count
   synthetic payload tests as live verification. If a browser script fails
   an assertion, inspect real state and adjust only to correct actual timing,
   selector or protocol differences, not to weaken the acceptance.
8. **Scope.** No arbitrary repo expansion, new durable evidence service,
   remote collection, Foundry integration, or new CI. Existing historical
   experiments and tracked workflow are unchanged. The implementation does
   not certify distributed behavior or public-deployment readiness. The
   receiving host owns the real acceptance and debugging, not another feature
   round. Any open test is explicitly listed above.

## Execution ledger for this delivered source

| Gate | Actual result |
|---|---|
| `git rev-parse HEAD`, initial `git status --short` | Exact requested commit; clean supplied tree. |
| `build_catalog.py`, `discovery.py`, `build_preview.py`, `verify_catalog.py`, `check_discovery.py` | Passed with refreshed generated artifacts; 14 cards, 19 scenarios, 17 laws, 30 anchors; lexical index and conservative invalidation. |
| `check_evidence.py` | Passed, including loss/cancelled manifests and false no-gap rejection. |
| Node module syntax; Python compileall | Passed. |
| `TAX_CHROMIUM=/usr/bin/chromium python3 scripts/check_preview.py` | Passed normal desktop/mobile content smoke. |
| `TAX_CHROMIUM=/usr/bin/chromium TAX_PREVIEW_CONTENT=1 python3 scripts/check_workbench.py` | Passed 14 cards, 390px/200%, focus, keyboard, reduced motion, lenses, discovery, synthetic pin/epoch/eviction/unavailable/reconnect. |
| Direct `file://` `check_workbench.py` | Attempted; Chromium `net::ERR_BLOCKED_BY_ADMINISTRATOR`. Not verified. Host must run without fallback. |
| `git diff --check`, lock, unchanged original laws, unchanged existing CI | Passed; no CI executed. |
| ZIP CRC, extracted source inventory, required files and exact byte comparison | Passed; source manifest excludes itself, all other source files hashed. |
| Formatter, compile, Mix deps/setup/check/test, Credo, Dialyzer, ExDoc, assets.build | NOT RUN: no Elixir/Erlang/Mix. |
| `check_cli.py`, `check_live.py`, `check_live_restart.py`, `check_live_lifecycle.py` | NOT RUN: real BEAM/Phoenix unavailable. Runnable checks supplied. |
| Live assistive technology review | NOT RUN: no live app/screen reader. Manual steps above. |

`MANIFEST.json` is a source inventory, not runtime evidence or a Git signature.
Use `python3 scripts/check_source.py --write` if you distribute a modified
source tree; check current content before packaging. Do not commit dependency
or build directories, local exports, caches or evidence. The ZIP uses a
single `tax/` root and does not contain `.git` or local generated JS bundles.
