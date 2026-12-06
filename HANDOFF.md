# Tax — next workbench maintainer handoff

## Start here: your checkout is already applied and committed

Baseline: `739de443f2aa2ce7eab90eb90b7d886694a8e7bb`. Scope: acceptance
`00110_tax-next-build-docset/02-implementation-and-acceptance.md`, in order.
This is a source delivery, not a verified new BEAM release. Do **not** reapply
patches or solve a new dependency set. `mix.lock` is the real baseline lock;
its SHA-256 is `25c617484b066dff195d60fad9c3149434c168448c8958b27311bed28d48fee4`.
No GitHub Actions changes, CI runs, dependency updates or law changes were made.

Elixir, Erlang and Mix were unavailable in the delivery environment. Python
3.13.5, Node 22.16.0 and local Chromium/Playwright were available. The new
Elixir code and tests are authored, not compiled, formatted by Mix, analyzed,
or executed. A second independent OTP repository was not supplied. The real
endpoint and browser lifecycle gates are therefore outstanding. No generated
BEAM data, lockfile, runtime evidence or benchmark result has been invented.

## 1. Case-by-case acceptance matrix

**Executed** = actual local check; **authored** = implementation/test supplied,
receiving-host execution required. In particular, Python and synthetic
Chromium results cannot substitute for the real BEAM/LiveView gates.

| Case | Change / focused regression | Evidence / host gate |
|---|---|---|
| 1a Pulse ownership and truthful reporting | `Ledger.pulse/2` runs acquire and conditional release in one owner callback. Fresh bounded key per shared pulse; duplicate/denied acquire cannot release existing state. Both cards publish actual ordered transition values, common owner incarnation, run and per-card parent. `next_correctness_test.exs` tests isolated duplicate/full/repeated/24 concurrent calls, three sequential and six concurrent shared runs, per-card capture and final state. | Authored. `mix test test/tax/next_correctness_test.exs`; inspect per-run four accepted events and no residual permit. Existing heartbeat keeps ownership. |
| 1b Late conflicting Raft vote | `Raft.step/2` checks existing conflicting vote before majority reporting; no vote/leader mutation, rejected node/label. Test elects A, then B attempts to vote for A. Existing RAFT-1 unchanged. | Authored. Focused test plus `mix test test/tax/core_test.exs`. Paxos receives analogous defensive rejection where appropriate. |
| 1c Invalid reply, independent probe | `Model.frames` represents invalid action explicitly; `Run.compare_steps/6` reports `command_outcome` and `sample_status` independently, samples even after expected rejection, preserves order, continues expected invalid action and stops unexpected replies retaining partial comparison. No invented graph event for node-less rejection; evidence gap conservative. | Authored. Delivery `retry` at idle, then valid dispatch/confirm; rejected sample unchanged and continued. Unexpected reply + missing probe regression. Original independent mismatch/unknown and capture tests retained. |
| 1d Explicit validation | `Projection` and LiveView expose explicit validation status/message/attempt; renderer no longer interprets English prefix. Rejected draft survives unrelated updates; corrected acceptance clears error; UI ARIA reflects validation. | Current renderer fixture executed; LiveView tests and actual heartbeat script authored. |
| 1e Same-card navigation | Same-card route/intent no-op; same ordinary scenario no-op; real card/scenario change still cancels and resets (explicit scenario selection after custom input resets to curated scenario). Cursor/run/manifest retained on same card. | Authored LiveView test and active same-card lifecycle extension; current renderer fixture and browser selection passed. Real active-run and manifest checks pending. |
| 1f Capacity and retirement | Catch pinned task supervisor RuntimeError only for maximum-task capacity; report nested capacity even when outer worker owns last slot. Preserve worker ref/monitor, deadline, owner-death, stale-result, journal replacement and export logic. | Authored one-free-slot test and existing lifecycle tests. Confirm exception wording against locked Elixir/OTP, fix narrow match locally if needed. |
| 2a Single model source | `Tax.Core.Preview` + `mix tax.preview OUTPUT` export `Model.frames` for all 19 scenarios; both 2PC scenarios; preserve state, labels, node, order, rejected frame and authored walkthroughs. Only strip law verdicts/causal parents, mark illustrative. Python builder embeds export, no independent JS reducer. | Authored `test/tax/preview_test.exs`, `scripts/check_preview_parity.py`; no BEAM run. Historical preview preserved byte-for-byte. |
| 3a Live interaction identity | Shared keyed DOM patcher retains source/text nodes, form controls and timeline IDs; native range pointer drag freezes index→event-ID map until end; eviction never remaps a lost pin. Explicit focus recovery, draft and validation lifecycle, no stale controls. | Executed `scripts/check_renderer.py` with native pointer movement, synthetic eviction, selection, draft, follow/pin, reconnect; executed all-card shared renderer against historical fixture in memory. Actual `check_live_interactions.py` authored; real heartbeat remains pending. |
| 3b Accessibility / width | Shared DOM/ARIA, existing keyboard, reduced-motion and responsive behavior; source/slider/focus stable. | Content-mode extended browser suite passed including 390px/200% text and keyboard. Direct `file://` navigation blocked by environment policy; real screen reader/manual and real browser gates pending. |
| 4a Shared AST | Existing extractor evolved into `scan/1` module-local walker. Alias/import scope, group aliases, literal import filters, local definitions shadow imports, nested/multiple modules; unresolved dynamic, macro and branch behavior diagnosed. CLI and JSON batch call same extractor and matcher. | Authored `test/tax/extractor_test.exs`, `mix tax.match`, `mix tax.extract`; no AST execution. |
| 4b Bounded provenance | Python snapshot checks UTF-8, real lib tree, regular files, no symlinks, 256 files / 256 KiB each / 8 MiB total. Exact source slices and full-file digest, module-local matches, stable IDs, parser/rules/source revision; explicit parser classification in UI and manifest. | Executed lexical migration validation: ranges, hashes, references, ID stability, invalidation and limits. AST checks pending. |
| 4c Benchmarks | Independent fixture labels, candidate scores and explicit misses; external trusted checkout workflow below. | Executed lexical synthetic fixture only (see scores). No real repository/AST benchmark claim. |
| 5a Repeatability and archive | One generator, two identical passes, `--check` checks original bytes and restores on failure; catalog, discovery, frames, HTML, inventory. Legacy preservation mode cannot downgrade completed AST. Exporter excludes generated frames as well as other derived files. | Executed legacy two-pass generation and verification; full two-pass AST/preview pending. ZIP checked against manifest and extracted tree. |

## 2. Changed architecture and invariants

- `Ledger` remains the sole owner of shared permit state. Pulse returns actual
  intermediate transition values and owner PID; the intermediate value is not
  claimed to be a separately installed state or independent sample. `Observe`
  binds both mechanism records to the shared source/owner. Journal acceptance
  and state change are separate boundaries. Capture remains process-local.
- `Model` supplies the single transition sequence to both live and exported
  playback. `Preview` is only a provenance-redacting export; `build_preview.py`
  has no executable model semantics. An authored walkthrough still has empty
  modeled state. No runtime buttons, passed laws or invented causal edges in
  offline output. Keep all existing law predicates and curated identities.
- `Run` separates command reply, probe result, state comparison, retained
  event ID and manifest completeness. Failure/eviction/restart can latch a gap;
  completion never certifies a complete trace. No causal edge is invented across
  an unobserved action. Same-card selection cannot destroy a live run.
- `workbench.mjs` remains the single renderer, with keyed reconciliation rather
  than whole-root replacement. Event ID (not array position) identifies a pin;
  drag snapshots index mapping, not runtime state. Session transition and
  execution remain server-owned. No new frontend framework or runtime service.
- `Extractor` parses trusted syntax, not compiled semantics. `Matcher` consumes
  shared `priv/catalog/rules.json`; `tax.match` ranks module-local facts,
  `tax.extract` exports the same facts for the Python index. Python owns file
  boundary, byte digest, range excerpt, stable IDs and deterministic JSON.
  Parser identity and source/rules/tooling fingerprints change discovery
  revision; reviews additionally bind catalog revision. Never convert candidate
  coverage to probability or law evidence. Reopened identical module names
  are kept separate; their occurrence identity uses declaration line. Exact
  ranges are inclusive parser token lines, not character spans.
- `regenerate.py` orders the build, compares bytes, and rolls back derived
  outputs on error. `MANIFEST.json` distinguishes current catalog/discovery
  from historical preview and absent reducer export. The historical preview
  SHA-256 is `c9453e6178eb9daa41f01e7444a7c158926287af79420f301dfe28a9d7fbfc80`.
  Do not update it by hand. `preview/frames.json` intentionally absent until
  actual reducer export. No app/runtime evidence is stored in the package.

## 3. Receiving-host local execution sequence

Use the locally verified historical toolchain (Elixir 1.20.5 / OTP 29, or
compatible OTP 28). Use the existing lock. Commands are from the repo root.
Make a local environment for browser tools if needed. Never run CI.

```sh
elixir --version
mix local.hex --force
mix local.rebar --force
mix deps.get
MIX_ENV=test mix deps.get
mix assets.setup
python3 -m pip install -r scripts/requirements-dev.txt
python3 -m playwright install chromium
mix format
python3 scripts/regenerate.py
```

Expected: lock remains unchanged; formatter may modify newly authored code;
14 mechanisms, 19 scenarios, 17 laws and 30 source anchors; `ast-v1` discovery;
`preview/frames.json` newly generated by `mix tax.preview`, exact 19-scenario
embedding, no law verdicts, current catalog revision; two identical generation
passes. **Do not use `--legacy-no-beam` on the receiving BEAM host.** If compile
fails, diagnose and fix locally, format again, rerun the entire generator.
If the locked Task.Supervisor capacity message differs, adjust only the narrow
capacity detection and rerun saturation/retirement tests; never swallow other
RuntimeErrors. Check strict Credo and Dialyzer findings rather than weakening
checks. Source/line fingerprints must be regenerated after code formatting.

```sh
mix format --check-formatted
mix compile --warnings-as-errors
MIX_ENV=test mix compile --warnings-as-errors
mix test test/tax/next_correctness_test.exs test/tax/extractor_test.exs test/tax/preview_test.exs
mix test test/tax_web/workbench_live_test.exs test/tax_web/workbench_lifecycle_test.exs
mix test
MIX_ENV=test mix credo --strict
MIX_ENV=test mix dialyzer
mix docs --warnings-as-errors
mix assets.build
mix check
python3 scripts/regenerate.py --check
python3 scripts/check_source.py
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
python3 scripts/check_preview_parity.py
python3 scripts/check_evidence.py
python3 scripts/check_cli.py
mix tax.match lib/tax/runtime/ledger.ex
```

Expected: all focused and original tests pass; no compile warnings, Credo
issues, Dialyzer errors or ExDoc warnings. `--check` regenerates twice and
matches current files, with no drift. CLI identifies the Ledger GenServer
candidate scoped to its module, with matched and missing facts, not proof.
Discovery gate validates exact excerpts, hashes, stable IDs, invalidation and
bounds and prints actual AST fixture score (do not copy lexical result).
Expected fixture true positives Queue/genserver, Worker/task, Receiver/delivery,
Conditional/pubsub; known syntax-only decoy and dynamic dispatch miss remain
reviewable, not silently promoted. Record actual results and investigate any
additional FP/FN. Evidence archive check verifies reopen/filter/corruption/
deletion, CLI tests finite inputs/export/duplicate output and process isolation.

Browser (set `TAX_CHROMIUM` only if using installed system Chromium):

```sh
python3 scripts/check_preview.py
python3 scripts/check_workbench.py
python3 scripts/check_renderer.py
# Separate terminal, keep loopback server running for both scripts:
mix phx.server
```

```sh
python3 scripts/check_live.py
python3 scripts/check_live_interactions.py
```

Stop dev server before the following (each owns port 4000):

```sh
python3 scripts/check_live_restart.py
python3 scripts/check_live_lifecycle.py
```

Expected: offline 14-card navigation, reducer-backed frame parity, two 2PC
scenarios, illustrative law panels, keyboard, width/200%, reduced motion;
actual live 14 routes, seven finite commands, reviews, samples, two sessions,
reconnect, stable hash/source selection during heartbeat, held native drag,
rejected/accepted drafts, same-card cursor/manifest and changed-card reset.
Actual active-run cancellation, deadline, eviction, journal restart,
capacity, owner death, stale result, reconnect/remount and evidence export
must remain passing. If policy blocks direct offline file navigation, rerun
`TAX_PREVIEW_CONTENT=1 python3 scripts/check_workbench.py` only as a labeled
content fallback; direct loading remains unverified. `TAX_SOURCE_RENDERER=1`
is solely a historical-fixture/current-renderer diagnostic, not generated
preview parity or a real endpoint test. Manually check Tab/Shift+Tab, Enter,
Space, screen reader live status and focus, 390px and 200% text with real live
updates. Record exact observed outcomes; do not replace actual lifecycle gates
with fixture injection.

Finally (after all local fixes):

```sh
mix format
python3 scripts/regenerate.py
python3 scripts/regenerate.py --check
python3 scripts/check_source.py
git diff -- mix.lock .github/workflows
python3 scripts/export_review.py
git status --short
```

Review only intentional source/generated changes; retain original workflow and
lock. The exporter reads tracked files: stage the new reducer frame artifact
before final export if needed (it is deliberately excluded from the text
bundles). Commit your locally verified fixes and generated files, then check
source inventory again. If updating this handoff with actual host results,
regenerate inventory again before committing. Keep local evidence/logs out
of Git. There is no remote push or CI step in this workflow.

## 4. Generator order and identity

`mix format` precedes `python3 scripts/regenerate.py`. Each full pass:

1. `python3 scripts/build_catalog.py` — curated catalog with current source
   anchors and revision. Existing laws and semantic IDs retained.
2. `python3 scripts/discovery.py --output priv/catalog/discovery.json` — trusted
   source snapshot → `mix tax.extract` → module-scoped facts and candidate
   index. Compilation uses current catalog and current locked dependencies.
3. `mix tax.preview TEMP/frames.json` — canonicalize JSON into
   `preview/frames.json` (values are exclusively from BEAM).
4. `python3 scripts/build_preview.py` → shared renderer HTML; revision check.
5. `python3 scripts/check_preview_parity.py`, `python3 scripts/verify_catalog.py`.
6. `python3 scripts/check_source.py --write`, then `python3 scripts/check_source.py`.

The entry point repeats all six steps and compares byte identity. `--check`
also compares against initial artifacts and restores if stale. No timestamp or
random evidence is included in generated data. The parser and catalog revisions
are independent; exact source digests and evidence manifest revisions remain
visible. The no-BEAM fallback runs steps 1, 2 in explicitly lexical mode, 5
(catalog only) and 6, leaving old preview bytes untouched. It refuses downgrade
when AST index or BEAM frames already exist. The archive manifest records this
boundary: current generated catalog/index, older preview catalog revision,
null frame-export revision. The first full host pass replaces the historical
preview legitimately; commit that result rather than editing JSON or HTML.

## 5. Independent real repository evaluation (open)

Choose a trusted local OTP checkout with a fixed commit, no symlinks in `lib/`,
and within snapshot budgets. No fetching or executing its Mix project is
needed. Record checkout commit, scope and label reviewer before viewing
predictions; if too large, select and document a bounded snapshot of real files
with their original paths/digests (do not cherry-pick candidate hits). Label
**module/mechanism pairs** exhaustively against `priv/catalog/rules.json` and
mechanism definitions. Read implementation, not just names. Record reasons
and actual review time, resolve uncertain pairs independently or explicitly
exclude them rather than silently count them as negatives. Example label file
shape (illustration, not scored evidence):

```json
{
  "description": "checkout commit, exact lib scope, independent reviewer",
  "positives": [["Example.Queue", "genserver"]],
  "excluded": [["Example.Dynamic", "task"]],
  "human_review_time": "record measured duration"
}
```

```sh
git -C /path/to/otp-project rev-parse HEAD
python3 scripts/discovery.py --root /path/to/otp-project --project otp-project --output /tmp/otp-index.json
python3 scripts/check_discovery.py --root /path/to/otp-project --snapshot /tmp/otp-index.json --labels /tmp/otp-labels.json
# After a controlled edit, compare prior and current index:
python3 scripts/discovery.py --root /path/to/otp-project --project otp-project --previous /tmp/otp-index.json --output /tmp/otp-index-next.json
```

Expected: reproducible index for unchanged input; exact source ranges/hashes;
all changed snapshot reviews conservatively stale; actual precision/recall,
specific FP/FN, matched facts to review, exclusions. Record measured review
time and compare to lexical baseline only if run on identical scope/labels.
Macro expansion, dynamic dispatch, runtime exports, generated code, dataflow,
actual supervision topology and ownership are not established by AST facts.
Never index untrusted input: parser can allocate atoms. No browser path API.

## 6. Delivery execution ledger

Checks actually run locally (not inferred from baseline documentation):

| Command | Result |
|---|---|
| `git rev-parse HEAD`, initial `git status --short` | Requested full baseline, clean. |
| `node --check assets/js/workbench.mjs`, `node --check assets/js/app.js` | Passed syntax. |
| `python3 -m compileall -q scripts` | Passed Python syntax. |
| `python3 scripts/build_catalog.py`; `python3 scripts/verify_catalog.py` | 14 cards, 19 scenarios, 17 laws; 30 exact anchors verified. |
| `python3 scripts/discovery.py --legacy --output priv/catalog/discovery.json`; `python3 scripts/check_discovery.py --legacy` | Lexical transition index generated, exact ranges/hashes/references, stable IDs, conservative invalidation and input bounds passed. |
| `python3 scripts/check_evidence.py` | Passed reopen, run/revision filters, immutable write, corruption and delete. |
| `python3 scripts/formal_probe.py` | Existing Python exploration 12 states / 16 transitions safe; mutant counterexample start_a/start_b (10 discovered states / 11 transitions). Generated output unchanged; not an ExTLA execution. |
| `python3 scripts/foundry_projection.py` | Existing projection identities/bindings/atomic groups and dangling rejection passed; generated output unchanged. |
| `TAX_CHROMIUM=/usr/bin/chromium python3 scripts/check_preview.py` (baseline smoke, before updating assertions for reducer labels) | Historical 14-card fixture passed. New reducer-label smoke cannot execute until export. |
| `TAX_CHROMIUM=/usr/bin/chromium python3 scripts/check_workbench.py` (historical preview) | File navigation blocked (`net::ERR_BLOCKED_BY_ADMINISTRATOR`); direct-file gate not passed. |
| `TAX_CHROMIUM=/usr/bin/chromium TAX_PREVIEW_CONTENT=1 python3 scripts/check_workbench.py` | Historical fixture content mode passed. |
| `TAX_CHROMIUM=/usr/bin/chromium TAX_PREVIEW_CONTENT=1 TAX_SOURCE_RENDERER=1 python3 scripts/check_workbench.py` | Actual current renderer on in-memory historical fixture passed; no generated preview/BEAM claim. |
| `TAX_CHROMIUM=/usr/bin/chromium python3 scripts/check_renderer.py` | Actual current renderer fixture: selection, native drag across eviction, deliberate pin/follow, draft validation/focus/reconnect passed. |
| `python3 scripts/regenerate.py --legacy-no-beam` and same with `--check` | Two-pass preservation path and committed-byte comparison; see package verification record in external handoff. |
| `python3 scripts/export_review.py` | Exported tracked source/doc bundles after staging new source paths as intent-to-add; output not archived. |

Synthetic lexical fixture actual results: 4 true positives —
`Benchmark.Queue/genserver`, `Benchmark.Worker/task`,
`Benchmark.Receiver/delivery`, `Benchmark.Conditional/pubsub`; 2 false positives —
`Benchmark.Ambiguous/registry`, `Benchmark.Decoy/genserver`; 1 miss —
`Benchmark.Dynamic/task`. Precision 4/6 = 66.7%, recall 4/5 = 80%, six
candidates and ten matched facts to review. Human review time not measured.
These are **lexical-v1** results, not AST results and not a real repository.

## 7. Specific open work and stop conditions

1. Run formatter and first compile. Fix any syntax, warning, dependency or
   analyzer errors with existing lock; regenerate after every source change.
   New AST metadata/scoping, nested capacity exception shape and new tests are
   especially important receiving-host checks. Do not declare acceptance until
   full generation and focused/full tests pass.
2. Run full regeneration, preview parity and actual browser/CLI gates. The
   historical HTML does not contain the new reducer export or renderer; its
   retained status is intentional. No BEAM data has been synthesized.
3. Verify real heartbeat/native drag and rejected draft under update, same-card
   active worker preservation, cancellation/ref cleanup, capacity and journal
   gates. Diagnose any timing or selectors against actual Phoenix behavior;
   do not weaken the acceptance tests. Direct-file loading still needs a host
   that permits it; manual screen-reader behavior not verified.
4. Independently label an actual trusted OTP project and run both parser modes
   on the same scope if comparing; record false claims and review time. AST
   is syntactic, not complete static analysis. Keep unresolved diagnostics.
5. Maintain local execution and evidence distinction. No CI, remote collection,
   new deployment surface, external code execution, law weakening or fabricated
   results. Stop on drift or failure; repair, rerun and commit local fixes.
