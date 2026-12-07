# Validation and local acceptance

The historical local baseline `8a3cc32c8f3e33aff49eece19581fcc318c617bc`
passed 23 ExUnit checks, strict Credo, Dialyzer, ExDoc, and the two original
live Chromium scripts on Elixir 1.20.5 / OTP 29. The closeout at `739de44`
passed 31 ExUnit checks and all lifecycle suites. The current iteration passed
45 ExUnit checks, strict Credo, Dialyzer, ExDoc, deterministic AST/reducer
regeneration, CLI/archive gates, and all 7 offline and live Chromium suites;
[HANDOFF.md](../HANDOFF.md) records the complete execution ledger.

## Local checkout verification

Use the supplied lockfile. Install Elixir 1.20.5 / OTP 29 (or compatible OTP
28), Hex, Rebar, Python 3 and optional browser tools. From the root:

```sh
mix local.hex --force
mix local.rebar --force
mix setup
MIX_ENV=test mix deps.get
python3 -m pip install -r scripts/requirements-dev.txt
python3 -m playwright install chromium
mix format
python3 scripts/regenerate.py
mix format --check-formatted
mix check
mix docs --warnings-as-errors
mix assets.build
```

`mix check` uses the test environment by default. If a formatter check fails,
run `mix format`, regenerate all derived resources and recompile:

```sh
python3 scripts/regenerate.py
python3 scripts/regenerate.py --check
python3 scripts/check_source.py
python3 scripts/check_preview_parity.py
python3 scripts/check_renderer.py
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
python3 scripts/check_evidence.py
python3 scripts/check_preview.py
python3 scripts/check_workbench.py
python3 scripts/check_cli.py
```

Run `mix phx.server` in a separate terminal for `python3 scripts/check_live.py`
and `python3 scripts/check_live_interactions.py`.
Stop it before running `python3 scripts/check_live_restart.py` and
`python3 scripts/check_live_lifecycle.py`; each owns port 4000 and starts a real
endpoint using the stdin-controlled fixture. Pass `--chromium /path/to/chromium` to select a local browser. `check_workbench.py` defaults to direct file navigation. Only when a
host policy blocks that navigation, `--content` checks the same
content without verifying file loading. Do not weaken a live gate to a
synthetic test or change laws to make tests pass.

## Test inventory

| File | Acceptance |
|---|---|
| `test/tax/next_correctness_test.exs` | Owner-serialized pulses, late Raft conflict, independent rejection/probe, nested capacity |
| `test/tax/extractor_test.exs` | Scoped AST, aliases/imports, multiple modules, diagnostics and ranges |
| `test/tax/preview_test.exs` | Reducer frame parity, invalid actions, authored walkthroughs |
| `scripts/check_renderer.py` | Current shared renderer: native slider drag across eviction, selection and draft/focus |
| `scripts/check_live_interactions.py` | Actual heartbeat selection, native drag, rejected draft, correction and same-card navigation |
| `test/tax/core_test.exs` | Pure laws, state bounds and curated models |
| `test/tax/catalog_test.exs` | Catalog, source anchors and matching |
| `test/tax/runtime_test.exs` | Actual adapters, independent ledger probe, journal retention and epoch |
| `test/tax/workbench_extension_test.exs` | Finite inputs, independent mismatch/unknown probes, capture and scoped observation |
| `test/tax/application_acceptance_test.exs` | Seven adapters, boundaries, review revision, capture-ID eviction |
| `test/tax_web/workbench_live_test.exs` | Real LiveView routes and hook input/seek/review rejection |
| `test/tax_web/workbench_lifecycle_test.exs` | Ref ownership, stale messages, deterministic deadline order, abrupt owner death |
| `scripts/check_live.py` | Actual static assets, 14 routes/cards, model lenses, seven commands, two sessions, samples, custom inputs, reviews, keyboard and reconnect |
| `scripts/check_live_restart.py` | Real journal restart after completion |
| `scripts/check_live_lifecycle.py` | Real active barrier, cancellation, deadline, restart, eviction, navigation, capacity, export, reconnect/remount |
| `scripts/check_cli.py` | CLI finite boundaries, duplicate output and archive across processes |
| `scripts/check_preview.py`, `scripts/check_workbench.py` | Shared renderer and illustrative offline content, synthetic pin/epoch/freshness checks |

## Accessibility review

On the running workbench, check desktop and 390 px width at normal and 200%
text size. Traverse the skip link, search, navigation, scenarios, execution
source, run/cancel, graph nodes, timeline, lenses, laws, and inspector using
Tab, Shift+Tab, Enter and Space. Verify focus survives an actual heartbeat poll
and remains visible; if a pinned row disappears, focus moves to the execution
heading instead of a different row. Check selected/disabled semantics,
long labels, scrollable graph/tables and reduced motion. With a screen reader,
verify changing status and observation gaps are announced without repeating
unchanged status on every poll. The browser accessibility tree is a useful
supplement, not proof of screen-reader behavior or WCAG conformance.

## Acceptance boundary

Keep command completion, probe match/mismatch/unknown and evidence
completeness distinct. The local archive stores explicit bounded exports only.
The offline preview is illustrative; it cannot establish actual BEAM outcomes.
No remote collection, durable run service, arbitrary discovery, Foundry
integration, public deployment or publication is part of these local gates.
