# Tax living codebase atlas — maintainer handoff

## 1. Status and scope

**Implementation candidate; not a release-certified completion of the specification.**
Baseline: `0766493f9198db6f76a1a178f2fe8612d3f06088`. The baseline's recorded
verification is preserved in [docs/baseline-handoff.md](docs/baseline-handoff.md).
The full target specification is in [docs/atlas-spec/README.md](docs/atlas-spec/README.md).
The dependency lock is unchanged. No external service is required. The new root
is the atlas, the old `/mechanisms/:id` routes remain, and local lab controls
require explicit dev/test opt-in (`TAX_LAB=1`). No claim of a production-ready
runtime, distributed coordination implementation or universal proof is made.

This change implements a broad vertical slice: declared multiscale atlas,
source index, shared self-observation, isolated real-process lab, typed controls,
retained-prefix replay, source generation and offline rendering. Source-level
implementation is not the same as a passing release gate. The complete widget
buildout, instrumentation/evidence rigor and full live validation remain open.
No numeric completion percentage is asserted: the 27 gaps and 45 widgets vary
substantially in scope. The tables below enumerate every requirement ID instead.

### Verification boundary

This development environment lacked `elixir`, `erl`, `mix`, the locked Phoenix
build and dependency installation connectivity. It therefore could not compile,
format with Mix, run ExUnit, Credo, Dialyzer, ExDoc, Mix tasks, regenerate AST or
reducer-exported artifacts, start Phoenix, or run actual OTP/lifecycle/browser
integration tests. Do not interpret baseline passes as current passes. Chromium
was available but administrative policy blocked direct `file://` navigation.
The atlas HTML was exercised via `page.set_content` instead, without external
requests. This validates the offline rendering path, not direct-file navigation
or LiveView. Generated legacy catalog/discovery/preview artifacts intentionally
retain their baseline semantic revision rather than inventing BEAM results;
`verify_catalog.py` is expected to reject their stale implementation revision.
The manifest records the legacy/current mismatch. Formatting and regeneration
are mandatory first host tasks, before final acceptance. New tests are authored
but **not executed on BEAM**. Fix any compile, lint, formatting or test failures;
do not waive checks to make the candidate green.

### Decisions

- Curated descriptor and lexical exact excerpts, not a general semantic indexer.
  Every generated source range has an exact file digest and excerpt; the range
  starts at a lexical declaration or file start, and is not a parsed full body.
- Commit-pinned source URLs use the detected GitHub origin and HEAD blob equality.
  Unpublished commit existence is not probed. Metadata is resolved at sampler
  startup; restart the server after a commit, edit or remote change. Existing
  workbench links keep their original behavior; verified atlas links are separate.
- The shared sampler polls bounded known local seams approximately once per
  second and coalesces notifications. Its point samples are not a consistent cut.
- Store, Authority and Sink share a physical owner. The lab is one local run in
  one VM, not a cluster. Worker kill/suspend and reset affect only the opted-in
  laboratory. No arbitrary module, path, shell or remote operation is exposed.
- The synced-file experiment uses an exclusive temporary file, file sync, close
  and same-directory rename, with a write-blocked replacement owner. This is a
  limited process-replacement experiment, not power-loss or cross-VM durability.
- Replay derives state from captured owner post-state reports, not future live
  samples. Only the active run's retained epoch is navigable; no multi-run archive.

## 2. Source map and operational flow

| Area | Main paths |
|---|---|
| Curated topology, mapping, coverage | `scripts/build_atlas.py`, `priv/catalog/atlas.json`, `lib/tax/atlas/descriptor.ex` |
| Git/source identity | `lib/tax/atlas/source_links.ex` |
| Shared read-only sample and capture | `lib/tax/atlas/{self,sampler,capture}.ex`, `lib/tax/runtime/{journal,observe}.ex` |
| Lab supervision and command dispatch | `lib/tax/lab/{supervisor,controller,scenarios}.ex` |
| Actual execution owners | `lib/tax/lab/{pool,store,store_logic,channel,worker,storage}.ex` |
| Routes and LiveView | `lib/tax_web/{router.ex,live/atlas_live.ex}`, `assets/js/app.js` |
| Atlas renderer and CSS | `assets/js/atlas/{entry,dom}.mjs`, `assets/css/app.css` |
| Offline generation | `scripts/build_atlas_preview.py`, `preview/atlas.html` |
| Regression and focused tests | `scripts/check_atlas.py`, `test/tax/{atlas,lab}_test.exs`, `test/tax_web/atlas_live_test.exs` |
| Deterministic build | `scripts/regenerate.py`, `scripts/check_source.py`, `MANIFEST.json` |

```mermaid
flowchart LR
  D[Curated descriptor and source resolver] --> S[Shared sampler]
  T[Tax read-only probes] --> S
  C[Bounded capture] --> S
  S -->|PubSub head notification| V[Atlas LiveView]
  V --> R[Shared atlas DOM]
  R -->|Typed local intent| L[Lab controller]
  L --> P[Pool]
  L --> A[Store / Authority / Sink]
  L --> W[Worker A/B]
  W --> H[Channel]
  H --> A
  A --> H
  H --> W
  L --> C
  P --> C
  A --> C
  H --> C
  W --> C
  D --> O[Offline declared renderer]
```

Read the graph from `/` or `/atlas`; open a subsystem, role, source excerpt or
related edge. Use the source index and coverage links to reverse-navigate.
The browser requests a shared frame; it does not independently poll every owner.
A command contains a schema version, unique command ID, expected VM/descriptor/run
context, selected logical target and expected incarnation, fixed operation name,
validated arguments and confirmation when required. The server checks these.
Acknowledgement is not proof of a commit. Compare actual Store, Worker, Pool and
Channel snapshots. Lab commands are never enabled in fixture/replay or offline.

## 3. Gap-by-gap disposition

**I** = substantive implementation exists; host verification and remaining gate
conditions still required. **P** = partial implementation; work specifically
remains. **O** = open. No I row means release passed.

| Gap | Status | Current implementation and outstanding work |
|---|---|---|
| G01 overview | I | Root system map, group tiles, VM totals, sample status; improve unique physical group totals and live coverage. |
| G02 graph | I | Stable curated IDs, typed edges, containment, aliases and verifier; expand port specificity and observable boundary mappings. |
| G03 scales | P | Overview/circuit/interior/inspector/source pages, deep links; live camera persistence, history/selection restore and complete spotlight remain. |
| G04 original cards | I | Preserve original routes/library; run full regression; atlas-to-card realization backlinks need expansion. |
| G05 Git origin | I | Normalize supported GitHub remotes, pin commit, verify working bytes and excerpt against HEAD; host remote-click test, publication status and live refresh pending. |
| G06 source associations | P | File and lexical symbol anchors, node/edge reverse lookup; exact per-widget, guard, event, port and control annotations not complete. |
| G07 self inspection | P | Named services, ledger, journal, registry, sessions, supervisor/task counts; complete dynamic children and workbench sessions/disposable runs need adapters. |
| G08 identity | P | Stable opaque incarnation hashes, same Store aliases, stale command check; full instance lifecycle and aggregate dedup remain. |
| G09 instrumentation | P | Fixed probes, owner reports and commands; standardized adapter contracts, producer sequence and independent evidence on all boundaries remain. |
| G10 sampling | I | One coalesced sampler with 60-point same-incarnation history; verify actual cost, timestamp freshness and overload behavior. |
| G11 frames | P | Versioned frame/context, explicit live/replay/fixture, prefix fold; full contract validation and modeled/independent evidence projection incomplete. |
| G12 run owners | I | Controller, DynamicSupervisor/run tree, Pool, Store, Channel and two statem workers; verify shared lifetime, limits and monitor behavior. |
| G13 fencing/dedup | I | Exact activated epoch, attempt/owner/payload checks, dedup and effect record; prove via actual independent tests including conflicts and mutations. |
| G14 delivery | I | Async hold/release/suppress, timeout uncertainty and positive reconcile; full correlation/negative evidence inspector still incomplete. |
| G15 commands | P | Typed fixed operations, target/context/confirmation checks, scripted barriers; stronger per-cross-target incarnation checks, full lifecycle/outcome evidence and negative matrix remain. |
| G16 shared lifecycle | I | Lab separate from socket, old disposable workbench unchanged; multi-client/disconnect/lifecycle tests unrun. |
| G17 persistence | I | Volatile and synced-file profiles, quiescent gated replacement and comparison; verify real filesystem and failed write, malformed record, replacement failure paths. |
| G18 capture | P | Baseline and bounded prefix, explicit missing parents/cap, active-run pin, export; producer sequences, complete gap reporting, lost capture/restart and full evidence reconstruction remain. |
| G19 circuit | P | Declared graph/list, typed filters, select edge and neighbors; ports/alias brackets/observed per-edge animation and two-sided spotlight incomplete. |
| G20 timeline | P | Cursor and accessible recent event table with causal parent IDs; full swimlanes, retained event pagination, frozen drag and historical sampling incomplete. |
| G21 evidence/laws | P | Independent live owner probes separate from historical owner reports; comprehensive belief/evidence split, scoped law projection and negative-control mutants not implemented. |
| G22 lenses | P | Lens filters and state/metric inspector; full synchronized failure, resource and authority overlays remain. |
| G23 UX | P | Search, tree, badges, breadcrumbs, forms, errors, responsive DOM; all specialized widgets, WCAG/manual AT, live UX and interaction states incomplete. |
| G24 offline | I | Shared renderer, declared-only atlas preview; legacy generation retained; direct-file QC and full illustrative composite fixture sequences pending. |
| G25 coverage | P | Generated file inventory, node mappings and exact excerpts; hand-curated per-boundary/per-widget source coverage remains. |
| G26 host QC | O | Static and content browser checks performed; actual two-client and lifecycle scripts/manual release tests, AT and full host suite pending. |
| G27 export | I | Explicit active capture JSON with VM/revision context; host test bounds, failed/reset/pinned export and browser download. |

## 4. Widget-by-widget coverage

The following uses the same I/P/O notation. A generic state table is not a
completed specialized widget. Legacy views remain functional at source level;
legacy regression and fresh derived artifacts are mandatory.

| Widget | State | Remaining conditions or implementation |
|---|---|---|
| UI01 project/revision | P | Header, repo and dirty flag; copy and publication/ref detail. |
| UI02 mode/transport | I | Explicit modes/disconnect and refresh; verify reconnect. |
| UI03 search | I | Path/symbol/node/edge matches; complete keyboard palette tests. |
| UI04 breadcrumb/history | P | Hierarchy and browser routes; restore live camera/focus and context. |
| UI05 tree/list | I | Navigable tree and graph alternative; verify AT. |
| UI06 VM strip | P | Actual global metrics; unique mapped physical totals/drill. |
| UI07 group tile | P | Declared child navigation; live per-group aggregates incomplete. |
| UI08 graph | P | Typed declared edges, select/drill/zoom/list; richer ports and activity. |
| UI09 lens/filter | P | Lens filtering; complete specialized overlays and stable selection. |
| UI10 micro-instrument | P | Phase/status in tiles; role-specific fields and age. |
| UI11 alias bracket | P | Alias identities/inspector; visual bracket and aggregate dedup. |
| UI12 port activity | P | Declared typed edges; observed send/receive/commit edge overlays. |
| UI13 boundary spotlight | P | Edge inspector/related nodes; two-sided evidence comparison. |
| UI14 lifecycle | P | Incarnation/status and worker fault controls; full replacement history. |
| UI15 state machine | P | Actual phase/field display, original model cards; bespoke lab transition diagram/guards. |
| UI16 state/diff | P | State table; same-incarnation diff and typed field provenance. |
| UI17 source excerpt | I | Exact excerpt and conditional immutable link; host click/copy verification. |
| UI18 source index | P | Search and reverse nodes; exact guard/widget/edge/AST candidate reverse indexing. |
| UI19 library | I | All 14 legacy templates reachable; richer realization backlinks. |
| UI20 model/laws | I | Preserved legacy renderer; fresh reducer artifacts and regression. |
| UI21 real fixture | I | Preserved workbench paths; verify old lifecycle. |
| UI22 swimlanes | P | Event table/cursor only; visual causal lanes, markers and full retained prefix. |
| UI23 cursor | P | First/prev/next/range/live; play/pause, last and full frozen identity behavior. |
| UI24 event table | P | Latest 64 capture records with parents; full filter/sort/pagination. |
| UI25 evidence split | P | Separate owner reports and independent current probes; correlated belief/evidence panel. |
| UI26 law/guard | O | New scoped law result and evidence panel, assumptions and mutation validation. |
| UI27 resources | P | VM/process samples; physical dedup and per-role capacity semantics. |
| UI28 sparkline | P | Same-incarnation point history; time-scaled gaps, selectable points and rates. |
| UI29 capacity | P | Pool snapshot and resize form; bespoke permit visualization and identity selection. |
| UI30 jobs/attempts | P | Bounded job records and commands; full selectable attempt history/table. |
| UI31 authority/effect | P | Actual Store state and activation/restart form; specialized table and guard evidence. |
| UI32 envelopes | P | Actual channel state and hold/drop/release forms; envelope table and fault attribution. |
| UI33 workers | I | Typed worker forms and state, explicit confirmation; verify actual stale-incarnation checks. |
| UI34 scenario | P | Six runnable scripts, progress via controller snapshot; separate visual scenario selector and source-linked barrier inspector. |
| UI35 commands | P | Typed forms, confirmation, ack/error/history; complete acceptance-to-independent-outcome lifecycle and rejection audit. |
| UI36 reset/profile | I | Confirmed explicit reset/profile; richer pre-reset export dialog and duplicate/reset races. |
| UI37 capture quality | P | Cap/head/dropped and unavailable history; producer gaps/epochs and detailed quality inspector. |
| UI38 supervision | P | Declared topology and sampled counts; live child tree/monitor events. |
| UI39 discovery | P | Original candidate review retained; new atlas integration and stale generated discovery refresh. |
| UI40 coverage | I | Mapped files and static dispositions; complete adapter/widget coverage metadata. |
| UI41 export | I | Scoped explicit JSON from active capture; actual download and bound checks. |
| UI42 error/reconnect | P | Mode/unavailable/notice; verify slow connection, rejection and reconnect/refresh. |
| UI43 tooling | P | Mapped build/config/docs; revision audit, copy instructions and tooling-specific panel. |
| UI44 sessions | P | Bounded registered atlas session entries; original workbench and ephemeral run identities. |
| UI45 barrier evidence | P | Current script step/expected/observed fields and cancel; source and event-linked dedicated panel. |

## 5. Laboratory and correctness exercises

Run with a fresh reset per scenario; use volatile unless noted. For each, inspect
independent owners and capture events, not command status alone. A script
completion reports that its implemented barriers were observed, not proof of all
specification laws. S01/S02/S03/S05/S06/S07 are scripted; S04 has pure negative
checks; S08 has capture-cap/prefix checks; S09 has a direct ExUnit sequence. S04,
S08 and S09 still need complete UI scenario workflows. Full scenario and guard
requirements are in `docs/atlas-spec/09-live-lab-runtime.md` and `12-acceptance-and-validation.md`.

| Scenario | Independent acceptance observation |
|---|---|
| S01 clean | Store commit_count=1, matching result, Worker A done, Pool held_count=0. |
| S02 stale request | Hold A, activate B, release A; stale rejection with commit_count=0 before B dispatch; final count=1. |
| S03 lost reply | Store commits once, Channel suppresses reply, Worker A unknown after timeout; retry/duplicate reuse and positive lookup reconcile without another effect. |
| S04 conflict | Exact epoch, owner, attempt, scope, operation key and payload conflicts reject without mutation; run real-path conflict and negative mutants too. |
| S05 pause/crash | Real suspend, mailbox behavior, kill and replacement opaque identity; release only dead owner's permit; held message survives until explicitly released/reset. |
| S06 capacity | Actual permits and bounded queue; rejected excess, shrink guard; final permit count and effect counts independent. |
| S07 persistence | Fresh synced-file run; compare full Store snapshot and independently read file before/after quiescent replacement; new incarnation; no additional commit. Also volatile replacement must block/reset and not imply recovery. |
| S08 capture | Retain prefix up to cap, no future data at earlier pin, cap/dropped visible, stale epoch unavailable; test producer failure and capture restart. |
| S09 reset | Reset while request held and worker suspended; new run/epoch, no held permits/messages/effects; old command and pinned replay rejected. |

Operational boundaries: queue is bounded (8 queued, 32 known jobs); one shared
run, two workers; no data recovery across VM restart. Capture uses up to 512
records and a 4 MiB encoded-record/baseline budget; full transport envelope and
all edge-level loss accounting still need measurement. Metrics retain at most
60 samples per current physical ID/metric/incarnation. Commands and history
are bounded; verify limits, timeouts and behavior during blocked owners. Inspect
`controller.ex`, `worker.ex`, `store_logic.ex`, `storage.ex` and `capture.ex` for
actual implementation; do not rely on documentation for proof of behavior.

Known design risks to close: failure between permit acquisition and authority
activation; partial/ambiguous grant and dispatch; timeout vs known rejection;
worker terminal update races; script cancellation without rollback; capture
producer loss; stale cross-target worker selection during authority transfer;
file replacement acknowledgment and quiescent barriers under concurrent
messages. A crashed controller must not retain usable old run context. Any
unsupported persistence recovery must block writes until reset. Do not add
arbitrary control of application-wide processes to resolve these issues.

## 6. Full local QC procedure

### 6.1 Toolchain and regeneration (blocking first step)

Use a real local checkout with Elixir 1.20.x (baseline 1.20.5), compatible OTP
(baseline 29), Hex/Rebar, Python 3, Git and Chromium. Work on loopback only.
Record `git rev-parse HEAD`, `git status --short`, `git remote -v` (redact private
credentials if any), `elixir --version`, `mix --version`, `python3 --version`,
Chromium version, OS and filesystem. Preserve `mix.lock`; review any dependency
changes rather than resolving opportunistically. Run the following sequentially;
a failing command is a blocker to investigate, not something to skip.

```sh
mix local.hex --force
mix local.rebar --force
mix setup
MIX_ENV=test mix deps.get
python3 -m pip install -r scripts/requirements-dev.txt
python3 -m playwright install chromium
mix format
mix compile --warnings-as-errors
MIX_ENV=test mix compile --warnings-as-errors
mix assets.build
python3 scripts/regenerate.py
python3 scripts/regenerate.py --check
mix format --check-formatted
python3 scripts/check_source.py
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
python3 scripts/check_preview_parity.py
```

`regenerate.py` must run the full AST/reducer path; do not use the lexical
transition option to declare acceptance. If formatting or fixes change any
source files, repeat full regeneration; the atlas includes exact byte hashes.
Check `MANIFEST.json`: `derived.legacy_matches_implementation` must be `true`.
The first full regeneration is expected to change baseline derived files.
Commit refreshed artifacts only after deterministic second-pass verification.
If any tests/README/handoff text change subsequently, refresh the source
inventory and atlas again before verifying. Git source links are strongest
after committing and publishing; restart the server to refresh source metadata.

### 6.2 Automated BEAM and offline gates

With the lab opt-in unset for ordinary unit tests (the lab tests start their
own supervisor), execute:

```sh
mix test test/tax/atlas_test.exs --trace
mix test test/tax/lab_test.exs --trace
mix test test/tax_web/atlas_live_test.exs --trace
mix test
mix check
mix docs --warnings-as-errors
python3 scripts/check_evidence.py
python3 scripts/check_cli.py
python3 scripts/check_preview.py
python3 scripts/check_renderer.py
python3 scripts/check_workbench.py
python3 scripts/check_atlas.py
```

Use `TAX_CHROMIUM=/path/to/chromium` when using a system Chromium. Ensure it
allows direct-file navigation. `TAX_PREVIEW_CONTENT=1` explicitly selects the
weaker content fallback for the atlas check and is **not** sufficient for A16.
The focused tests must pass repeatedly, not merely once. Rerun with different
ExUnit seeds and examine OTP error logs; stress reset during suspend, Store
replacement, and lost replies. Verify no orphan processes or permits and check
normal old workbench startup without `TAX_LAB` enabled. If compile/format/lint
errors are found, resolve them in source and regenerate rather than lowering
warnings-as-errors or disabling the checks.

### 6.3 Live browser and operational checks

Start the original loopback endpoint with lab explicitly enabled:

```sh
TAX_LAB=1 mix phx.server
```

In a separate terminal:

```sh
python3 scripts/check_live.py
python3 scripts/check_live_interactions.py
```

Open two independent tabs at `http://127.0.0.1:4000/`. The original workbench
remains at `/mechanisms/admission` and `/mechanisms/:id`. The baseline browser
scripts may assume the old root; correct their route assumptions to preserve
actual regression coverage, not to bypass assertions. The specification also
calls for `scripts/check_atlas_live.py` and `scripts/check_atlas_lifecycle.py`;
these new automated harnesses remain outstanding. Until they exist, conduct the
following manual procedures and capture screenshots, command logs and independent
owner assertions. Manual results do not substitute for the missing automation.

1. Open the root atlas. Verify the eight top-level group destinations, each
   subsystem circuit, role interior, neighbor link and source index/coverage.
   Traverse both directions, reload a deep URL, exercise back/forward and
   keyboard focus; inspect invalid IDs and mode queries. Repeat in fixture,
   live and replay. The original 14 templates must remain available.
2. Confirm the app/VM counts, registered process state, session list and ledger
   values independently in an IEx endpoint (`iex -S mix phx.server` instead of
   the above). Compare `Tax.Atlas.Sampler.latest()`, `Tax.Runtime.Journal.atlas_snapshot()`,
   `Supervisor.count_children(Tax.Supervisor)`, `Registry.count(Tax.Registry)`,
   `:erlang.system_info(:process_count)` and named worker identities. Counts
   are point samples, so compare within a bounded observation interval rather
   than asserting cross-process simultaneity. Verify static nodes are not
   advertised as live processes and Store aliases are not counted three times.
3. Navigate Lab -> Controller, select Reset lab and profile `volatile`, confirm,
   execute. Check both clients see the same run and owner identities. Open Pool,
   Store, Channel and both workers and inspect actual fields. Run the six scripts
   from section 5 on fresh resets. Observe the state before the barrier, at the
   barrier and after the barrier. Set S07 to `synced-file`. Compare actual
   independent owners (commands below). Confirm failed operations are not
   displayed as committed effects. With a paused worker, the sampled state
   should be unavailable rather than guessed; the permit remains held until
   authoritative terminal/reclamation evidence.
4. Independently check owner snapshots in the endpoint VM, not a separate
   `mix run` process. For example:

   ```elixir
   Tax.Lab.Controller.snapshot()
   Tax.Lab.Pool.snapshot()
   Tax.Lab.Store.snapshot()
   Tax.Lab.Channel.snapshot()
   Tax.Lab.Worker.snapshot("a")
   Tax.Lab.Worker.snapshot("b")
   Tax.Atlas.Capture.read()
   ```

   Do not call a suspended worker snapshot repeatedly. It has a bounded call
   timeout; use the sampler's suspended/unavailable state. For S07 use a test
   configuration with `:lab_storage_root` set to a fresh private writable temp
   directory, inspect its record through `Tax.Lab.Storage.read(path, run)`,
   compare the complete validated data before and after the supported owner
   replacement, and check record/version/epoch/count equality. Verify no orphan
   temp is promoted. Test a blocked or missing file and volatile restart in
   isolated fresh runs. Clean test storage only when the owning run is stopped.
5. With live head advancing, pin a prior event using First/range/Previous.
   In replay, check the displayed owner states are from the retained prefix
   only, controls disabled, and no later commit evidence leaks backward. Export
   JSON and validate its run, epoch, descriptor, positions, size and parent
   references. Reset in the other tab; old pinned replay must be explicitly
   unavailable, not rebound to the new run. Return live explicitly. Exercise
   capture cap and dropped count with test fixtures; compare pure prefix fold.
6. Close tab A, navigate tab B away to a legacy workbench, then reconnect to
   atlas. Shared lab run should continue independently of both tabs. Verify
   the old workbench disposable owner is cleaned up by its original lifecycle.
   Create stale commands in one client, reset/crash in the other and submit
   the old request; check rejection and unchanged new-run state. Test duplicate
   command IDs, wrong target/args/context, malformed input and replay/fixture
   command attempts. Try concurrent reset, script cancel and in-flight replies.
7. Stop/restart the server and deliberately interrupt the client network; verify
   transport disconnect label, disabled controls and no automatic resend or
   replacement with a fixture. Test sampler and capture restarts; ensure stale
   stream/epoch values cannot be treated as current. Verify publication link
   validity after Git commit and push using a known public source range. In a
   temporary clean test checkout change origin to SSH form, restart, inspect
   normalized HTTPS. Modify a mapped source line and restart; affected link
   must be disabled. Test absent origin, unsupported origin and missing files.
8. Visually review all routes at 1440, 1024 and 390 px, then 200% zoom. Test
   keyboard-only selection/Enter, tab order, skip link, labels and focus after
   samples; drag timeline, switch graph/list and test reduced motion. Listen
   with actual screen reader to navigation, command status and unavailable
   state. Check long source paths, event IDs, field values, narrow layouts,
   empty/dirty/unavailable states, console errors and external requests.
9. Measure two clients plus multiple disconnected/slow clients. Compare sampler
   interval/latency, process mailbox/heap/reductions, bounded retained samples,
   total capture bytes and server event rate. Turn off autonomous heartbeat in
   a test VM; atlas sampling must not itself advance legacy journal events.
   Exercise timeout/overload paths and ensure stale samples remain labeled.

Stop the endpoint before lifecycle scripts, which own port 4000:

```sh
python3 scripts/check_live_restart.py
python3 scripts/check_live_lifecycle.py
# Implement and then execute the remaining dedicated atlas harnesses:
# python3 scripts/check_atlas_live.py
# python3 scripts/check_atlas_lifecycle.py
```

### 6.4 Final gate register

| Gate | Status and required closeout |
|---|---|
| A01 legacy | Pending full BEAM/browser regression and fresh artifacts. |
| A02 graph | Static graph/ref/hash integrity exercised; full physical counts and ports pending. |
| A03 navigation | Offline content walkthrough exercised; complete live, camera, spotlight and widgets pending. |
| A04 source | Static exact ranges exercised; Git normalization/dirty/publication browser and full fine-grained associations pending. |
| A05 self | Code exists; actual named and dynamic probes/two-client counts pending. |
| A06 frame | Prefix/frame source and tests exist; runtime and strict normalization matrix pending. |
| A07 lab | Real-owner implementation and authored tests; execution and negative-control coverage pending. |
| A08 controls | Server typed dispatch and UI forms; live commands, independent evidence and all fault cases pending. |
| A09 replay | Prefix/export source and tests; cap/epoch/restart and actual browser verification pending. |
| A10 metrics | Shared sampled point history; alias, freshness, resource and overhead tests pending. |
| A11 transport | Coalesced PubSub notifications; reconnect/slow/two-client tests pending. |
| A12 lifecycle | Shared local lab/run and S09 test; dedicated browser lifecycle and stale-race tests pending. |
| A13 storage | Synced-file and gated replacement source; real FS, volatile contrast and failure tests pending. |
| A14 laws | Comprehensive scoped law panel and independent mutation testing open. |
| A15 accessibility | Offline content keyboard/width walkthrough exercised; live visual, zoom and AT tests pending. |
| A16 generation | Atlas generation and exact excerpt check; complete two-pass full BEAM, direct-file and fixture coverage pending. |
| A17 release | NOT MET; all required gates and work above must be closed. |

### 6.5 Capture the acceptance record

For every check keep command, exact result, tool versions, commit, descriptor and
catalog revision, run ID/epoch/incarnation where applicable, independent assertion,
observed failure and remedial commit. Record manual screenshots and AT listening
results, resource bounds and timing. Do not record local secrets or arbitrary
process state in evidence. Finish with `git diff --check`, lock diff review,
`python3 scripts/regenerate.py --check`, `python3 scripts/check_source.py` and
`git status --short`. Re-run affected gates after any fix. Release only when the
full A01–A17 matrix passes and the remaining P/O design requirements have been
implemented and independently checked.

## 7. Recommended continuation order

1. Install the required toolchain and make the current implementation compile,
   format and pass focused tests. Fix genuine owner/command/capture races and
   persistence errors first; regenerate all derived artifacts.
2. Complete the per-role widget buildout (UI15, UI22, UI25–UI32, UI34, UI38,
   UI44–45), observed edges/ports, source/guard/command mappings and multiscale
   camera/selection restoration. Implement the missing scoped law evaluation
   and mutation tests; never derive truth from a successful command animation.
3. Finish typed adapter/event/producer contracts, scope and gap accounting,
   replay and fixture sequences, independent snapshots and current physical
   aggregation. Add remaining scenario UI and exact cross-target incarnation
   guards; test contention, replacement, negative evidence and capture loss.
4. Add the dedicated real-browser atlas and lifecycle harnesses, run the full
   matrix above, visually verify and listen to AT, and measure bounds. Record
   results in this handoff without carrying forward a pass from the baseline.

## 8. Executed QC ledger for this implementation candidate

| Command / check | Actual result |
|---|---|
| `python3 scripts/build_atlas.py` | Generated descriptor successfully: 69 nodes, 144 edges; exact lexical anchors and file coverage. |
| `python3 scripts/build_atlas_preview.py` | Generated self-contained declared-only atlas HTML. |
| `python3 scripts/check_source.py --write` and `python3 scripts/check_source.py` | Source byte inventory written and verified; legacy/current revision mismatch explicitly recorded. |
| `node --check assets/js/atlas/entry.mjs` and `node --check assets/js/atlas/dom.mjs` | Passed syntax checks. |
| `TAX_PREVIEW_CONTENT=1 TAX_CHROMIUM=/usr/bin/chromium python3 scripts/check_atlas.py` | Passed static graph, reference, excerpt and content-based browser checks; drill, focus, disabled controls, source backlinks, coverage, 14 templates, widths 1440/1024/390 and no external requests. Direct-file gate not verified. |
| `python3 scripts/check_preview_parity.py` | Passed parity of retained baseline reducer export with baseline preview (19 scenarios); not a current implementation regeneration. |
| `python3 scripts/verify_catalog.py` | Expected failure: `stale implementation revision; regenerate catalog`. Blocking until full BEAM regeneration. |
| `git diff --check` | Passed tracked diff whitespace check. |
| Mix, ExUnit, AST/reducer generation, live endpoint and runtime/persistence tests | Not run: Elixir/OTP/Mix unavailable. |

The graph and offline preview were rebuilt from the final source inventory;
inspect the descriptor and manifest for exact final counts and digests. The
standalone atlas offline result is not a substitute for any BEAM/live gate.
