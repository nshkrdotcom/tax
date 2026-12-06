# Tax — next workbench maintainer handoff (locally verified)

## Start here: verified local closeout on Elixir 1.20.5 / OTP 29

Baseline: `739de443f2aa2ce7eab90eb90b7d886694a8e7bb`. Scope: acceptance
`00110_tax-next-build-docset/02-implementation-and-acceptance.md`, in order.
`mix.lock` is unchanged (`25c617484b066dff195d60fad9c3149434c168448c8958b27311bed28d48fee4`).
No GitHub Actions changes, CI runs, dependency updates or law changes were made.

All previously pending receiving-host gates from `00115_HANDOFF.md` have been
executed and verified locally on **Elixir 1.20.5 (compiled with Erlang/OTP 29)**:
formatting, warning-free dev/test compilation, 45 ExUnit tests (1 property, 44
tests), strict Credo (355 mods/funs, 0 issues), Dialyzer (0 errors, 0 skips),
ExDoc (`--warnings-as-errors`), `mix assets.build`, deterministic two-pass AST
and reducer regeneration (`ast-v1` `priv/catalog/discovery.json`, BEAM-exported
`preview/frames.json` and `preview/index.html`), CLI/archive gates, independent
trusted OTP repository evaluation (`hold_ledger`), and all 7 offline `file://`
and live Phoenix/Chromium Playwright suites.

## 1. Case-by-case acceptance matrix

| Case | Change / focused regression | Verified local result |
|---|---|---|
| 1a Pulse ownership and truthful reporting | `Ledger.pulse/2` runs acquire and conditional release in one owner callback. Fresh bounded key per shared pulse; duplicate/denied acquire cannot release existing state. `Experiments.pulse/1` emits per-card `emit_pulse/4` transitions with common owner incarnation and causal parents. | **Executed & passed.** `mix test test/tax/next_correctness_test.exs` (isolated duplicate/full/repeated/24 concurrent calls, 3 sequential + 6 concurrent shared runs, 4 accepted events/run, 0 residual permits) and `mix credo --strict` clean. |
| 1b Late conflicting Raft vote | `Raft.step/2` checks existing conflicting vote before majority reporting; no vote/leader mutation, rejected node/label. `Paxos` sequential scope documented. | **Executed & passed.** `mix test test/tax/next_correctness_test.exs test/tax/core_test.exs`; `RAFT-1` unchanged. |
| 1c Invalid reply, independent probe | `Model.frames` represents invalid action explicitly (`outcome: "rejected"`); `Run.compare_steps/6` reports `command_outcome` and `sample_status` independently, probes owner after expected rejection, halts on unexpected adapter error. | **Executed & passed.** `mix test test/tax/next_correctness_test.exs test/tax/workbench_extension_test.exs`. |
| 1d Explicit validation | `Projection` and LiveView expose explicit `input_validation` (`status`, `message`, `attempt`); renderer drops English-prefix coupling; ARIA reflects validation. | **Executed & passed.** `mix test test/tax_web/workbench_live_test.exs`, `check_renderer.py`, and real-endpoint `check_live_interactions.py`. |
| 1e Same-card navigation | Same-card route/intent and ordinary scenario re-selection are no-ops preserving cursor, active run and manifest; real card/scenario changes cancel and reset. | **Executed & passed.** `workbench_live_test.exs`, `check_live_interactions.py`, and `check_live_lifecycle.py`. |
| 1f Capacity and retirement | `RunWorker.capacity_error?/1` narrows `RuntimeError` rescue to `Task.Supervisor` maximum-task saturation; nested task reports capacity when outer worker takes the 16th slot. | **Executed & passed** on OTP 29 (`next_correctness_test.exs`, `workbench_lifecycle_test.exs`, `check_live_lifecycle.py`). |
| 2a Single model source | `Tax.Core.Preview` + `mix tax.preview` export `Model.frames` for all 19 scenarios (including both 2PC scenarios), stripping law verdicts/causal parents and marking `illustrative`. `build_preview.py` embeds the export with zero JS model reducers. | **Executed & passed.** `mix test test/tax/preview_test.exs`, `regenerate.py` (`preview/frames.json` + `preview/index.html`), `check_preview_parity.py`, `check_preview.py`, and direct `file://` `check_workbench.py`. |
| 3a Live interaction identity | Shared keyed DOM reconciliation (`workbench.mjs`) retains source/text nodes, form controls and timeline IDs; native range pointer drag freezes index→event-ID map until release; eviction never remaps a lost pin. | **Executed & passed.** Synthetic `check_renderer.py` and real Phoenix/Chromium `check_live.py`, `check_live_interactions.py`, `check_live_restart.py`, `check_live_lifecycle.py`. |
| 3b Accessibility / width | Shared DOM/ARIA, keyboard traversal, reduced motion, 390px at 200% text, status announcements without poll spam. | **Executed & passed** across direct-file `check_workbench.py` and live Chromium suites. Manual assistive-technology screen-reader listening remains open. |
| 4a Shared AST | `Tax.Knowledge.Extractor.scan/1` module-local walker resolves lexical aliases, grouped aliases and unambiguous imports, shadows local functions, isolates multiple/nested modules, and records dynamic/macro/branch diagnostics. Shared by `mix tax.match` and `mix tax.extract`. | **Executed & passed.** `mix test test/tax/extractor_test.exs`, `mix tax.match lib/tax/runtime/ledger.ex`, and `ast-v1` `priv/catalog/discovery.json` (39 files, 217 symbols, 878 facts, 9 candidates). |
| 4b Bounded provenance | Snapshot enforces UTF-8, regular files, no symlinks, 256 files / 256 KiB each / 8 MiB total; exact source slices/SHA-256 digests, stable IDs, conservative revision invalidation. | **Executed & passed.** `python3 scripts/check_discovery.py` (`ast-v1`). |
| 4c Benchmarks | Synthetic `experiments/held_out` AST corpus plus independent blind manual labeling and evaluation of real local OTP checkout `hold_ledger`. | **Executed & passed.** Synthetic AST: 4 TP, 2 FP, 1 FN (66.7% precision, 80.0% recall). Real `hold_ledger`: 4 TP, 0 FP, 0 FN (100% precision, 100% recall); see Section 5. |
| 5a Repeatability and archive | Two-pass deterministic `scripts/regenerate.py` + `--check`, source manifest verification, plain-text `export_review.py`, and leading-dash run-ID hardening in `evidence_store.py`. | **Executed & passed.** `regenerate.py`, `regenerate.py --check`, `check_source.py`, `check_evidence.py`, `check_cli.py`, `export_review.py`. |

## 2. Changed architecture and invariants

- `Ledger` remains the sole owner of shared permit state. `Ledger.pulse/2` runs
  acquire and conditional release in one callback and returns `{owner_pid, samples}`
  without claiming intermediate transitions were externally sampled states.
  `Observe` binds both mechanism records to the shared source/owner; journal
  acceptance and state change remain distinct boundaries.
- `Model` supplies the single transition sequence to both live and exported
  playback. `Preview` is a provenance-redacting export; `build_preview.py` has
  no executable model semantics. Offline output carries no runtime buttons,
  passed law verdicts, or invented causal edges.
- `Run` separates command reply (`command_outcome`), owner probe (`sample_status`),
  state comparison, retained `event_id` and manifest `observation_gap`. Same-card
  selection never cancels or resets an active run.
- `workbench.mjs` remains the single vanilla JS/SVG renderer, using keyed DOM
  reconciliation instead of `innerHTML` root replacement. Event IDs identify
  pins; pointer drag snapshots index-to-ID mapping until pointer release.
- `Extractor` parses trusted syntax without macro expansion or code evaluation.
  `Matcher` consumes shared `priv/catalog/rules.json`; `tax.match` and
  `tax.extract` invoke the same AST walker. Python owns file boundaries, byte
  digests, exact line excerpts, stable IDs and deterministic JSON serialization.
- `evidence_store.py` accepts `get -- <run_id>` / `delete -- <run_id>` (and
  `--run=<run_id>`) so URL-safe base64 run IDs starting with `-` are never
  misread as CLI flags.

## 3. Repeatable local verification sequence

From the repository root on Elixir 1.20.5 / OTP 29 (with Playwright Chromium
installed or `TAX_CHROMIUM` pointing to a local Chromium binary):

```sh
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
mix tax.match lib/tax/runtime/ledger.ex
```

Browser gates:

```sh
python3 scripts/check_preview.py
python3 scripts/check_workbench.py
python3 scripts/check_renderer.py
# Start loopback server in a separate terminal:
mix phx.server
python3 scripts/check_live.py
python3 scripts/check_live_interactions.py
# Stop mix phx.server first (the fixture scripts own port 4000):
python3 scripts/check_live_restart.py
python3 scripts/check_live_lifecycle.py
```

## 4. Generator order and identity

`mix format` precedes `python3 scripts/regenerate.py`. Each pass executes:

1. `python3 scripts/build_catalog.py` — curated catalog with current source
   anchors and revision.
2. `python3 scripts/discovery.py --output priv/catalog/discovery.json` — trusted
   source snapshot → `mix tax.extract` → module-scoped `ast-v1` facts and
   candidate index.
3. `mix tax.preview TEMP/frames.json` — canonical sorted JSON written to
   `preview/frames.json`.
4. `python3 scripts/build_preview.py` — standalone HTML with shared renderer and
   embedded reducer frames.
5. `python3 scripts/check_preview_parity.py` and `python3 scripts/verify_catalog.py`.
6. `python3 scripts/check_source.py --write`, then `python3 scripts/check_source.py`.

`regenerate.py` runs all six steps twice and verifies byte identity across
`priv/catalog/machinery.json`, `priv/catalog/discovery.json`,
`preview/frames.json`, `preview/index.html`, and `MANIFEST.json`, rolling back on
any failure. `--legacy-no-beam` refuses to downgrade an `ast-v1` checkout.

## 5. Independent real repository evaluation (executed)

Target: trusted local OTP checkout `hold_ledger` at fixed commit
`cad566cc7c75f9a3e6bb7432c82faae86c1768d3` (entire `lib/` tree: 15 regular `.ex`
files, 86,389 bytes, 0 symlinks; no Mix execution of the target project).

1. **Blind manual audit before running discovery** (measured human review time:
   `3m 15s` reading all 15 `lib/**/*.ex` files against mechanism definitions and
   `priv/catalog/rules.json`):
   - `HoldLedger.Application` → `supervisor`: starts `Task.Supervisor` and
     optional `HoldLedger.Server` via `Supervisor.start_link/2` (`:one_for_one`).
   - `HoldLedger.EffectExecutor` → `task`: dispatches monitored isolated work via
     `Task.Supervisor.async_nolink/2`, while `HoldLedger.Server` owns deadlines
     via `Process.send_after/3` and `Task.shutdown/2` across module boundaries.
   - `HoldLedger.Processor.Sim` → `genserver`: `use GenServer` + `handle_call/3`
     owning deterministic simulated processor state.
   - `HoldLedger.Server` → `genserver`: `use GenServer` + `handle_call/3` /
     `handle_info/2` single-owner sync-before-apply ledger runtime.
   - Pure functional modules (`Attempts`, `Composite`, `Environment`, `Event`,
     `Exposure`, `Journal`, `Ledger`, `Outbox`, `Processor`, `Spec`, `HoldLedger`)
     implement domain state/framing without OTP process shells: negative for the
     6 syntax rules.
2. **Executed AST evaluation** (`ast-v1`, revision
   `sha256:eab52873704c80349459bdd80dbebac67694953f32d06ed59fc6cfbe34c3184a`):
   - Indexed 15 files, 218 symbols, 511 `ast-v1` facts, 575 syntax diagnostics,
     4 candidates, 21 matched facts to review.
   - **True positives (4)**: `HoldLedger.Application/supervisor` (coverage 0.5,
     missing `call:Supervisor.which_children/1`),
     `HoldLedger.EffectExecutor/task` (coverage 0.5, missing `call:Task.yield/2`
     because shutdown/await lives in `HoldLedger.Server`),
     `HoldLedger.Processor.Sim/genserver` (coverage 1.0, 7 matched facts),
     `HoldLedger.Server/genserver` (coverage 1.0, 12 matched facts).
   - **False positives (0)**, **Misses (0)**, **Exclusions (0)** → Precision
     `4/4 = 100.0%`, Recall `4/4 = 100.0%`.
   - **Controlled edit invalidation**: appending a comment to
     `lib/hold_ledger/server.ex` with `--previous` reported
     `changed: ["lib/hold_ledger/server.ex"]` and conservatively marked all 4
     prior candidate IDs stale under the new snapshot revision.
   - **Lexical comparison on identical scope/labels** (`lexical-v1`, 15 files,
     121 symbols, 460 facts): produced the same 4 module/mechanism candidates on
     this codebase because `hold_ledger` uses top-level `GenServer`,
     `Supervisor.start_link/2`, and `Task.Supervisor.async_nolink/2` without
     aliased/nested decoys, whereas `ast-v1` captures all 218 module/function
     symbols with token-accurate multiline ranges and 575 explicit branch/macro/
     dynamic-call diagnostics (`module.authorize/3`, `module.lookup/2`,
     `module.void/2` in `HoldLedger.EffectExecutor`).

Synthetic `experiments/held_out` AST corpus (`ast-v1`, revision
`sha256:c2b5219721e64eac2cc5d31c86ac7a9e3b584dc76926279bda8b605fcdbfaf9b`):
4 true positives (`Benchmark.Conditional/pubsub`, `Benchmark.Queue/genserver`,
`Benchmark.Receiver/delivery`, `Benchmark.Worker/task`), 2 expected reviewable
false positives (`Benchmark.Ambiguous/registry`, `Benchmark.Decoy/genserver`),
1 expected dynamic-dispatch miss (`Benchmark.Dynamic/task`); precision `66.7%`,
recall `80.0%`, 6 candidates and 10 matched facts.

## 6. Local QC fixes and execution ledger

Fixes applied during receiving-host QC:

1. Refactored `Tax.Runtime.Experiments.pulse/1` into `emit_pulse/4` with
   `Enum.each/2` so `MIX_ENV=test mix credo --strict` passes with zero warnings
   or nesting issues.
2. Updated `scripts/evidence_store.py`, `scripts/check_cli.py`, and
   `scripts/check_evidence.py` to support `--` and `--run` when URL-safe base64
   `Observe.run_id/0` identifiers start with `-`.
3. Updated `README.md`, `CHANGELOG.md`, `HANDOFF.md`, and `guides/` (`01_start`,
   `07_knowledge`, `08_implementation`, `11_validation`) to reflect verified
   `ast-v1` / BEAM-exported artifacts and regenerated the deterministic bundle.

Executed local gates:

| Gate | Observed result |
|---|---|
| `mix format --check-formatted` | Passed. |
| `mix compile --warnings-as-errors` (dev & test) | Passed with zero warnings; `mix.lock` unchanged. |
| `mix test` | Passed: 45 checks (1 property, 44 tests), 0 failures. |
| `MIX_ENV=test mix credo --strict` | Passed: 50 files, 355 mods/funs, 0 issues. |
| `MIX_ENV=test mix dialyzer` | Passed: 0 errors, 0 skipped, 0 unnecessary skips. |
| `mix check` & `mix assets.build` | Passed. |
| `mix docs --warnings-as-errors` | Passed (HTML, Markdown `llms.txt`, EPUB generated cleanly). |
| `python3 scripts/regenerate.py` & `--check` | Passed: two byte-identical AST + reducer-export passes; zero drift. |
| `verify_catalog.py`, `check_discovery.py`, `check_preview_parity.py`, `check_source.py` | Passed: 14 cards, 19 scenarios, 17 laws, 30 anchors, 130 tracked inventory files, `ast-v1` index, exact 19-scenario reducer parity. |
| `check_evidence.py`, `check_cli.py`, `mix tax.match lib/tax/runtime/ledger.ex` | Passed (including `-dash_run` archive get/delete, CLI boundaries, and module-scoped `Tax.Runtime.Ledger` AST candidate). |
| `check_preview.py`, `check_workbench.py` (direct `file://`), `check_renderer.py` | Passed in Chromium (including direct `file://` load, 390px at 200% text, reduced motion, keyboard, and synthetic drag across eviction). |
| `check_live.py`, `check_live_interactions.py` (against `mix phx.server`) | Passed: 14 live routes, 7 adapters, two sessions, reconnect, live heartbeat text selection, held native range drag, rejected/accepted drafts, same-card preservation. |
| `check_live_restart.py`, `check_live_lifecycle.py` | Passed: real journal restart, epoch replacement, pin loss, observation gap, active-run barrier cancel/deadline/eviction/saturation/owner-death, and export. |
| `python3 scripts/export_review.py` | Passed: refreshed `/tmp/tax/{elixir,support,docs}.txt` excluding derived artifacts. |

## 7. Remaining scope boundaries

- Manual screen-reader listening (e.g. Orca/NVDA/VoiceOver announcement cadence
  during live polls) and manual visual contrast review remain human assistive-
  technology checks outside automated Chromium gates.
- AST discovery remains syntactic (`Code.string_to_quoted` without macro
  expansion or interprocedural dataflow); human candidate review remains
  mandatory.
