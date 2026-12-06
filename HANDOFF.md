# Maintainer handoff — Tax workbench continuation

## 1. State of your committed working tree; first commands

You have applied and committed the contents of `tax.zip` on top of the verified
local baseline `05d8f51509898f027108a8d3eb66a96b26ff133c`. Your new commit is a
continuation, not a fresh spike or a replacement implementation. The new commit
SHA is yours; the archive does not contain Git metadata or fabricate a commit.
The source snapshot supplied for this work included that exact commit and a clean
working tree. The resolved `mix.lock` is byte-for-byte unchanged (SHA-256
`25c617484b066dff195d60fad9c3149434c168448c8958b27311bed28d48fee4`). No new Hex
runtime dependencies are needed for the delivered code. The original law modules
and original test files are preserved; six focused ExUnit regressions are added.

Start here **from the committed working tree**, not by reapplying the archive.
Run these before declaring the continuation verified. Use Elixir 1.20.5 and OTP
28 for CI parity; repeat on OTP 29 for local parity. Do not skip formatting just
because the catalog is currently exact: formatting changes source hashes.

```sh
git status --short
git log -2 --oneline
elixir --version
mix local.hex --force
mix local.rebar --force
MIX_ENV=test mix deps.get
git diff --exit-code -- mix.lock
python3 -m pip install -r scripts/requirements-dev.txt
MIX_ENV=test mix format
python3 scripts/build_catalog.py
python3 scripts/discovery.py --output priv/catalog/discovery.json
python3 scripts/build_preview.py
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
MIX_ENV=test mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
MIX_ENV=test mix test
MIX_ENV=test mix credo --strict
MIX_ENV=test mix dialyzer
MIX_ENV=test mix assets.build
```

Expected: clean initial tree; unchanged real lock; zero warnings; all original
17 checks and the 6 new ExUnit cases pass; format/Credo/Dialyzer green. **These
are expected outcomes, not observed results.** Elixir, Erlang and Mix were not
installed in the implementation environment, so no real formatter or BEAM gate
ran on the continuation. Formatting will likely change the newly authored Elixir
files; regenerate all three derived artifacts afterward. Inspect actual findings,
fix them rather than weakening tests, then commit the formatting/fixes and the
regenerated artifacts. If Hex resolves differently, review the real lock diff;
do not blindly replace it. The original local baseline previously passed these
gates (see checkpoint). That does not certify the new code.

For dev assets/docs and real browser gates, after the above passes:

```sh
MIX_ENV=dev mix deps.get
MIX_ENV=dev mix assets.setup
MIX_ENV=dev mix assets.build
MIX_ENV=dev mix docs
python3 -m playwright install chromium
MIX_ENV=dev mix phx.server
```

In a separate terminal (or set `TAX_CHROMIUM=/path/to/chromium` if installed):

```sh
python3 scripts/check_live.py
```

Stop the dev server first, then execute the dedicated local-only restart gate:

```sh
python3 scripts/check_live_restart.py
MIX_ENV=test mix run scripts/peer_fixture.exs
```

The restart script launches its own dev endpoint on 127.0.0.1:4000 and drives
journal STOP/START through local stdin only. Port 4000 must be free. No fault
control was added to the web endpoint. If the original live check fails, run it
in isolation first; do not assume the new harness is an independent oracle for
all LiveView behavior. The peer fixture is opt-in and unverified on BEAM.

## 2. Baseline and scope

The supplied `00010_tax-docset/00_checkpoint.md` supersedes the initial design
bundle's historical "no lockfile / no BEAM" notes. It confirms successful CI at
`7d8979c` (1.20.5/OTP 28), local quality gates on OTP 29, 17 ExUnit checks,
seven actual adapters, two shared observation sessions, sample and reconnect
smoke, and original offline smoke. The exact Git baseline contains those fixes
including `f01c3c3`. No checkout of a different public revision was substituted.
The original catalog still has 14 mechanisms, 19 scenarios, 17 law records and
30 exact anchors. The current implementation is a broad continuation with
vertical slices and feasibility prototypes, **not a claim that every backlog
acceptance gate is closed**.

Status terminology: **I** = implemented slice; **P** = partial/prototype;
**V** = actually verified in this environment; **B** = BEAM/live gate blocked;
**O** = open acceptance work. Historical pass means baseline only.

## 3. Ticket-by-ticket implementation and validation matrix

| Ticket | Delivered implementation | Validation and remaining acceptance |
|---|---|---|
| T-001 | Preserved real resolution and original Mix constraints. | Historical pass; B: deps.get, warnings-as-errors on 28/29. |
| T-002 | Content-addressed catalog/index and preview regenerated; exact hash/range and schema validator. | V: 30 anchors, 14 IDs, full JSON Schema, deterministic builders. B: real formatter; regenerate after it. |
| T-003 | All original tests and laws retained, added six focused regressions. | Original 17 historical pass. B: new and full ExUnit. |
| T-004 | Same LiveView + renderer, typed projections and task refs. | V: offline renderer. B: real mount, assets and socket protocol. |
| T-005 | Original configured quality gates and docs retained, updated continuation docs. | B: strict Credo, Dialyzer, ExDoc; resolve actual findings. |
| T-006 | Preserve shared heartbeat/run separation, scoped manifests. | Historical live pass; B: two clients/all adapters rerun. |
| T-007 | I: async_nolink task ref, cancellation/deadline, epoch-qualified pinned cursor, unavailable state, reconnect waits for fresh payload, gap latch. | V: synthetic pin eviction/replacement, unavailable, reconnect. B: actual restart harness + ExUnit. O: disconnect while task active, task saturation/cancel/late-result races, repeated real reconnect. |
| T-008 | I: mobile responsive/relative typography, focus, keyboard graph, long label fit, reduced-motion autoplay disabled. | V: 14 cards at 390px and 200% text, keyboard, reduced motion, graph/sequence/quorum. B: actual browser, manual screen reader/focus visibility, long-label and high zoom audit. |
| T-101 | I: Raft/Paxos quorum matrix over model state, threshold, role/member inspector independent of cursor. | V: both preview matrices and member selection. B: actual model state and all quorum transitions. |
| T-102 | I: generic typed lane sequence, explicit parent IDs and missing parents; declared graph not inferred cause. | V: sequence renderer all cards. B: real correlation and cross-epoch rejection; O: richer separate actor lanes and explicit cross-run evidence protocol. |
| T-103 | I: card lenses, lanes, optional quorum schema, cross-reference validation. | V: JSON Schema and exact refs, one card multiple views. O: formal version negotiation and richer compound node/role primitive schemas. |
| T-104 | I: finite capacity 1–4, 1–16 actions, keys A–D; strict server validation; shared model/runtime input via UI and CLI. | B: ExUnit + real UI; O: configurable member/schedule inputs for distributed models. |
| T-105 | I: separate owner snapshot after each command reply, expected vs sampled fields, mismatch/unknown distinct; admission, GenServer, delivery. | B: actual probes and mutant tests; V: UI projection only. O: independent comparisons on other adapters and independent transition implementation. |
| T-106 | I: run ID, revision, descriptor version, inputs, start/end, status, cancellation, captures and gap. Browser/CLI export. | V: synthetic rendering/archive. B: task result/cancel/timeout ownership; O: durable run ownership across LiveView replacement, event completeness and gap accounting under load. |
| T-107 | I: expanded existing live browser script for 14 cards/7 adapters, lenses, custom input/probe, mobile/reconnect; separate restart harness. | B: run both scripts on actual endpoint. V: original and expanded offline smokes. O: real review, negative inputs, concurrent cancellation coverage. |
| T-201 | I: trusted bounded `lib/**/*.ex` snapshot, stable file/module/function IDs, exact line evidence and content revision. | V: exact references and file SHA. P: lexical definition-head range, not full AST body; no dynamic indexing or arbitrary paths in web UI. |
| T-202 | P: shared versioned rule registry, lexical aliases/behavior/callback/call facts, literal children-list candidate relation; original AST matcher remains. | V: held-out facts and source excerpts; O: AST-backed scope resolution, full supervision graph, contradiction rules and call-site disambiguation. |
| T-203 | I: Discovery inspector shows evidence, missing/contradictions/unresolved, accept/refine/reject bound to revision; no automatic promotion. | V: offline navigation. B: live review validation. P: session-local only; contradictions currently empty, explicitly not proof of absence. |
| T-204 | P: mechanism to exact bundled source, source anchor to candidate, candidate evidence to source snippets. | V: source/discovery navigation. O: first-class arbitrary indexed symbol browser, multiple matches for source and exact candidate anchor backlinks. |
| T-205 | P: separate synthetic project with known positives, decoys, dynamic miss and labels. | V: 4 TP/2 FP/1 FN, precision 66.7%, recall 80%, 6 candidates/10 facts reviewed; no human review time. O: real held-out project independently labeled; report timing and error taxonomy. |
| T-206 | I: revision includes rule content, file SHA and catalog revision; previous snapshot impact reports changed paths and conservatively invalidates all affected review context. | V: edited fixture invalidates reviews. B: runtime stale review refusal. O: actual incremental indexing and finer dependency impact; current build is full bounded scan. |
| T-301 | I: source hash/anchor, catalog and instrumentation version, stable logical instance, owner/observer incarnation, field and parent bounds. | B: actual stamped events; P: common safe field allowlist, not per-mechanism typed schemas; some adapters label adapter observer not owner, no arbitrary tracing. |
| T-302 | P: opt-in local token-scoped read seam, constant-time hash compare, 64-event read and capture budgets, explicit omission and drops. | B: runtime auth/budget tests; O: real remote authenticated transport, per-source rate limits, opt-in stream, explicit end-to-end loss under load. No remote endpoint added. |
| T-303 | P: generated ExTLA 0.6.0 safe/mutant modules and same atomic action Python exploration. | V: 12 safe reachable states, 16 transitions; two-start capacity counterexample. B: actual ExTLA compilation/check in separate scratch project; no new Tax lock entry. |
| T-304 | I/P: harness commands then independent owner calls; controlled `:sys.replace_state` seed mutants for capacity and duplicate identity; original laws locked. | B: six new ExUnit cases. O: harness-controlled interleavings, delivery mutant, replayable fault trace and ExTLA refinement conformance. |
| T-305 | I/P: explicit export + opt-in local JSON archive, no-overwrite atomic link, digest, byte/run quotas, read/list/delete/prune. | V: reopen, integrity, cross-run rejection, immutable write, deletion. O: automated service integration, crash consistency including directory fsync/concurrent writers, durable review store and source snapshot retention. |
| T-306 | P: fixed opt-in two local `:peer` nodes, independent real ledgers and survivor probe after stopping one; documented fault world. | B: peer script unrun on OTP. O: structured causal replay artifact, schedules/fault sets and multi-owner real coordination. No real consensus claim. |
| T-307 | P: local declared canonical fixture with roles/templates/bindings, stable instances, atomic groups, same graph/sequence projection concepts. | V: identity and group preservation, invalid reference rejection. O: upstream Foundry schema/API contract and actual workbench card import, source/refinement binding. No upstream service contacted. |

## 4. Architecture and behavior

The core design remains one local Mix application with a functional model core,
a minimal OTP ownership shell and one shared machinery contract. Do not fork
semantic implementations for different lenses or promote observations to model
truth. Existing `Admission`, `Delivery`, `Fence`, `Raft`, `Paxos`, `TwoPhase`
laws are unchanged. Graphs retain their declared structure; sequences use
explicit parent IDs, and quorum tables read member maps at the cursor. The
preview is a curated illustration, never an Elixir evaluator. An observer
sample is local evidence and a comparison is derived, not a general proof.

### Runtime and UI paths

- `lib/tax/core/inputs.ex`, `session.ex`, `model.ex`, `comparison.ex` — bounded
  user input, same reducer, stable scenario-local frame IDs, exact sampled
  fields (strict equality), unknown if evidence is incomplete. Frame IDs are
  scoped by mechanism/scenario/inputs and are not globally unique event IDs.
- `lib/tax/runtime/run.ex` — shared run workflow used by UI and CLI. Admission
  and GenServer use an isolated real ledger; Delivery uses actual gen_statem.
  Each command returns before a separate owner probe; command state is not the
  comparison oracle. The reducer used by the shell is still the same core, so
  this proves scoped boundary behavior only, not independent semantics.
- `lib/tax_web/live/workbench_live.ex` — one task per connected session, monitored
  through `Task.Supervisor.async_nolink`, ref-scoped result and DOWN, cancel,
  10-second deadline with timer cleanup, supervisor max_children 16. Changing
  card/scenario cancels and discards previous session manifest; export before
  navigation. Brief disconnect can reconnect to the same LiveView; a new mount
  starts fresh. An abrupt LiveView death may leave a bounded fixture worker
  alive until its own bounded calls finish; `terminate` is best-effort, not
  durable ownership. Task cancellation does not prove effects were rolled back.
- `lib/tax/runtime/observe.ex`, `journal.ex`, `local_observation.ex` — runtime
  instrumentation version and source hashes, logical and opaque boot-scoped
  incarnations. Causal parent refs must be explicitly supplied, retained in
  the same run/mechanism; missing references remain separate. Arrival order and
  timestamps are not proof of causality. 256 retained global samples; 64 per
  captured run, accepted/dropped counts, bounded fields and refs. Heartbeat is
  a fixed trusted local periodic sample outside run capture. Local token seam
  is disabled by default; no remote RPC/trace surface or arbitrary PIDs exposed.
- `assets/js/workbench.mjs`, `assets/css/app.css`, `assets/js/app.js` — one DOM/SVG
  renderer; three lenses; source and member inspection independent of cursor;
  no silent pinned-event replacement. Epoch-qualified event identity survives
  poll; if evicted/unavailable, cursor shows no active frame until explicit
  follow/selection. Fresh payload required after reconnect. Preserve input
  draft/focus where possible. `prefers-reduced-motion` disables autoplay.
- `lib/mix/tasks/tax.run.ex` — same bounded input/run path; optional terminal
  `--output NEW_FILE` writes a JSON bundle without overwriting. `mix tax.match`
  remains the AST extractor entry point; no user-selected module evaluation.

### Discovery and assurance paths

- `scripts/discovery.py`, `priv/catalog/rules.json`, `priv/catalog/discovery.json`,
  `lib/tax/knowledge/{matcher,discovery}.ex` — developer-generated trusted index
  and rules, compiled read-only; exact full-line snippets for lexical matches,
  revision and IDs. The rule score is structural matching, not confidence in a
  law. No dynamic dispatch or semantic ownership claim. Basic aliases are
  restricted to unique literal module-level aliases; grouped/scoped/repeated
  aliases, macro expansion, sigils, nested/dynamic syntax may be unresolved or
  misclassified. Literal children-list evidence is a candidate, not proof of a
  running supervision relationship. Review decisions are bounded and session
  local, not persisted, and never modify the canonical catalog.
- `scripts/formal_probe.py`, `experiments/formal/` — atomic groups over one
  permit and two delivery phases, no network or liveness guarantee. Model
  exploration and mutant are generated from same declarative actions. The
  Python checker is not ExTLA. Separate scratch Mix project for pinned
  ExTLA 0.6.0; no speculative dependency or fake lockfile.
- `scripts/evidence_store.py` — explicit operator-owned archive outside BEAM,
  no server database/persistence service. Maximum 100 bundles, 512 KiB per
  file, 256 events, immutable path per run; digest detects accidental damage,
  not adversarial tampering. Prune only with `--apply`. Keep matching source
  snapshot separately; source revision/hash is pinned, bytes not all archived.
- `scripts/peer_fixture.exs` — finite local standard_io peers, code path from
  trusted VM, bounded startup/calls. Stop one node; survivor retains local
  state. No network cluster, consensus or clock replay. OTP API assumptions
  must be confirmed on OTP 28/29.
- `scripts/foundry_projection.py`, `experiments/foundry/` — proposal for an
  adapter seam, canonical input supplies declared roles and atomic groups;
  Tax only projects. This is not a full integrated card or validated upstream
  Foundry model. No semantic authority transferred from Foundry to Tax.

## 5. Exact reproducible workflows

### Offline and code-generation gates

```sh
python3 scripts/build_catalog.py
python3 scripts/discovery.py --output priv/catalog/discovery.json
python3 scripts/build_preview.py
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
python3 scripts/check_evidence.py
python3 scripts/formal_probe.py
python3 scripts/foundry_projection.py
node --check assets/js/workbench.mjs
node --input-type=module --check < assets/js/app.js
TAX_CHROMIUM=/usr/bin/chromium python3 scripts/check_preview.py
TAX_CHROMIUM=/usr/bin/chromium python3 scripts/check_workbench.py
```

Use your local Chromium path or omit the environment variable for Playwright's
installed browser. Expected: 14 IDs, 19 scenarios, 17 laws, 30 exact anchors;
35 source files and 9 discovery candidates before formatter changes, exact
file/symbol/fact refs; original and expanded offline smoke both pass. The new
smoke uses controlled synthetic events for cursor/loss/reconnect checks and
must not be reported as a real BEAM integration test. `git diff` generated
files after each rebuild: unchanged source/rules should produce byte-identical
output. On stale anchor, regenerate after formatting; never edit excerpts
manually or bypass the verifier.

### Live vertical slices

On the dev endpoint select admission, expand Finite simulation inputs, enter
capacity 1 and `acquire A`, `acquire B`, `release A` on separate lines. Apply;
step model and see rejection of B. Run: expect 4 independent comparisons
including initial state, all match, and terminal completed manifest. Try
capacity 0, key Z or a seventeenth action: reject without changing the accepted
configuration. Open a second tab in Observe mode and confirm shared heartbeat
and run mode filters. Select delivery timeout, check no extra attempt is inferred
from unknown outcome. Switch to Raft/Paxos quorum and inspect a member without
moving the cursor. Sequence rows show explicit parent refs only; the graph's
structural edges are not observed causal links. In Discovery inspect evidence,
reject/refine a candidate, and verify that no law/status silently changes.

For CLI and archive:

```sh
MIX_ENV=test mix tax.run admission --inputs experiments/admission_inputs.json --output /tmp/tax-run.json
python3 scripts/evidence_store.py --store evidence-local import /tmp/tax-run.json
python3 scripts/evidence_store.py --store evidence-local list
# Use the listed run ID in place of RUN_ID:
python3 scripts/evidence_store.py --store evidence-local get RUN_ID
python3 scripts/evidence_store.py --store evidence-local prune --older-than-days 30
python3 scripts/evidence_store.py --store evidence-local delete RUN_ID
```

Expected: fresh file, finalized manifest, 5 comparisons (initial plus four
commands), correlated retained events, immutable archive read across separate
Python processes; duplicate import rejected. Remove or rename the output file
before rerunning. Browser Export run is another input to the same archive;
export captures the current retained window only. A lost sample is not filled
in from modeled state. Archive's digest is not a signature. Never commit
exported evidence, secrets, or local archives.

For source invalidation, save the current discovery file to `/tmp/old-index.json`,
edit a trusted source, rebuild catalog, then run:

```sh
python3 scripts/discovery.py --previous /tmp/old-index.json --output priv/catalog/discovery.json
python3 scripts/build_preview.py
python3 scripts/check_discovery.py
```

Expected: changed path list and conservative stale candidate IDs. A catalog
revision change also invalidates reviews. Recompile to load new embedded index.
Review of an obsolete revision is rejected. Revert the test source change and
regenerate if this was only a diagnostic exercise.

### Feasibility gates

The finite composition's Python exhaustive result is 12 reachable states and 16
transitions, no violated invariant. Guard-removal mutant reaches both permits
held after `start_a`, `start_b` (shortest trace length two). In a separate scratch
Mix project, add `{:extla, "== 0.6.0"}` to deps, copy
`experiments/formal/spec.ex` into `lib`, then run `mix deps.get`,
`mix extla.check TaxFormal.Safe`, `mix extla.check TaxFormal.Mutant`. Expect
safe finite result and mutant capacity violation. Actual ExTLA API, type/guard
support and unchanged-variable action semantics are pending confirmation. Do
not add the scratch project's lock to Tax. Reference: package's versioned
README at https://hex.pm/packages/extla/0.6.0/files (not the older GitHub DSL).

`MIX_ENV=test mix run scripts/peer_fixture.exs` should report two separate local
owner probes and the survivor unchanged after A stops. `:peer.start_link` with
`connection: :standard_io`, wait_boot and `:peer.call/5` is based on OTP API
reference https://www.erlang.org/doc/apps/stdlib/peer.html; verify on both
releases, including code-path propagation, Elixir application startup and exit
cleanup. It uses no arbitrary remote inputs. The adapter seam's test is
`python3 scripts/foundry_projection.py`; it rejects dangling refs and preserves
atomic groups and role bindings, but requires real Foundry contract review.

## 6. Actual execution ledger (this continuation)

Environment: Python 3.13.5, Node v22.16.0, Chromium 144.0.7559.96, Playwright
1.57.0, jsonschema 4.26.0. No Elixir, Erlang, Mix or real Elixir formatter.

| Check actually executed | Result |
|---|---|
| Source archive baseline `git rev-parse HEAD`, initial status | Exact 05d8f51 full SHA; clean. |
| Baseline and updated `verify_catalog.py` | Pass; 14 IDs, all references, 30 exact source hashes/excerpts, full schema validation. |
| `build_catalog.py`, `discovery.py`, `build_preview.py` | Pass; 14/19/17, revisioned source index, standalone preview. |
| `check_discovery.py` | Pass; exact references, conservative invalidation, synthetic benchmark 4 TP/2 FP/1 FN; 66.7% precision, 80% recall, 6 candidates/10 matched facts; human time not measured. |
| `check_evidence.py` | Pass; reopen, run/revision filtering, no overwrite, corruption detection and deletion. |
| `formal_probe.py` | Pass; full finite exploration and controlled mutant counterexample. |
| `foundry_projection.py` | Pass; role binding, atomic groups, identity preservation, dangling ref rejection. |
| `node --check assets/js/workbench.mjs` and app module syntax | Pass; not browser bundler or LiveView compatibility. |
| `check_preview.py` with system Chromium | Pass; original 14-card regression unchanged. |
| `check_workbench.py` with system Chromium | Pass; 14 cards, 390px/200% text, keyboard, reduced motion, sequence/quorum, discovery, synthetic pin/epoch/eviction/unavailable/reconnect. |
| `git diff --check`, unchanged lock and original test files | Pass. |
| ZIP extraction/CRC and source manifest validation | Pass on final packaged tree; single tax/ root, no Git/deps/build/cache, exact lock and required source/test/docs/scripts/catalog/preview. |
| All new BEAM tests, real formatter, compile, Credo, Dialyzer, ExDoc, asset build | NOT RUN; runtime absent. |
| Live browser/restart, real local observation, peer/ExTLA | NOT RUN; supplied harnesses and first-run steps, no fabricated verification. |

Baseline verification in the checkpoint is inherited history, not a new run.
The source index has `lexical` provenance and exact ranges, not authoritative
AST facts. Formal result is a complete exploration of the small specified model,
not a proof of the implementation or of distributed coordination. No external
codebase or canonical upstream Foundry source was provided for T-205/T-307.

## 7. Diagnosis and next priorities

1. **P0 — run actual toolchain first.** Start with `mix format` then regenerate;
   inspect compiler output for new Elixir map/guard/macros and task API. Check
   `test/tax/workbench_extension_test.exs` in isolation (`mix test` with path and
   `--trace`), then full suite. Task, journal and discovery compiled resource
   APIs are unverified. `Task.Supervisor.async_nolink` result/DOWN ordering,
   `Task.shutdown`, LiveView reconnect hook, `:crypto.hash_equals`, CLI exclusive
   File.write mode and `:peer` standard_io assumptions need live confirmation.
   Pinned APIs consulted: https://elixir.hexdocs.pm/1.20.5/Task.Supervisor.html
   and https://phoenix-live-view.hexdocs.pm/Phoenix.LiveView.html; actual pinned
   dependencies remain the authority. Credo/Dialyzer may flag new long functions
   or map types; refactor and rerun rather than suppress diagnostics.
2. **T-007/T-008/T-107:** make real browser/restart checks green, including task
   cancellation during reconnect, journal unavailable mid-run, saturated
   supervisor, disconnect while command active, stale result after selection,
   two clients and re-mount behavior. Inspect dev server logs and browser
   console; if state stuck stale, ensure hook `reconnected` requests `refresh`
   and the server publishes authoritative `tax:state`. Verify epoch-qualified
   pin, not sequence index; verify focus visibility manually, zoom, screen
   reader, contrast, and all long labels. `check_live_restart.py` logs server
   tail on error; ensure port 4000 is free and assets were built. If actual
   dev watchers fail, run `mix assets.setup` and `mix assets.build` first.
3. **P1:** validate finite editor and CLI failure modes; extend independent
   probes to non-model adapters only where an independently defined expected
   predicate exists. Make event capture completeness explicit when a run's
   retained events are evicted; current manifest detects epoch/dropped/missing
   probe gaps and renderer marks comparison IDs outside retained window, not
   universal completeness. Preserve original law strength. Improve task
   ownership across abrupt view death and capture start-failure results.
4. **P2:** use actual AST extractor for revisioned fact store and scope-aware
   resolution; support precise function bodies and supervision edges with
   provenance. Expand source-symbol navigation and multiple matches. Persist
   explicit review records only with a deliberate requirement/retention model.
   Validate on independently labeled real second codebase, report human
   review time and misses. Current synthetic benchmark is only a feasibility
   test. If index stale, rebuild after formatting and recompile; do not edit
   generated facts by hand. Rule revision and source revisions are separate
   from runtime journal epoch.
5. **P3:** validate ExTLA checker against Python finite result (separate deps),
   then design a refinement mapping and independent controlled conformance
   harness for actual runtime owners. Run the peer fixture on OTP 28/29, record
   structured causal schedules and declared fault worlds, never replay wall
   clock order as cause. Define authenticated remote collector and explicit
   opt-in/rate limits; the local token seam is not a public security boundary.
   Add durable trace integration and retention with tested crash/concurrency
   semantics; current archive is an explicit bounded export, not a durable
   collector. Obtain upstream Foundry contract, integrate normalized cards
   without making Tax semantic authority. Keep new dependencies traceable to
   T-303/T-305/T-306/T-307 and resolve genuine lockfiles only.

## 8. Packaging and source traceability

`MANIFEST.json` records the continuation's file digests and checks. It is an
archive inventory, not runtime evidence or a Git signature. After your fixes,
regenerate it if distributing another source snapshot; the runtime does not
read it. The tree includes original tests, the committed lockfile, all sources,
CI/configuration, generated catalog/index and preview, experiments and docs.
No dependency/build directories, Git metadata, local caches, or private
credentials are supplied. The original development/test local-only placeholder
secrets in committed config are not credentials for any deployed service. Do
not expose this workbench publicly. No publication or deployment was attempted.
