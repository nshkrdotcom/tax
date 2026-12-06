# Validation and release gates

**Continuation:** the historical checks below describe the pre-continuation
baseline. See [maintainer handoff](../HANDOFF.md) for current tests and gates.

## Local checkout verification

The committed lockfile is in use. GitHub Actions passed on Elixir 1.20.5 / OTP 28.
On OTP 29, compilation, formatting, the catalog validator, ExUnit, strict Credo,
Dialyzer, ExDoc and asset bundling passed.

To repeat the live browser smoke, run `mix phx.server` in one terminal. In another,
install Playwright and its Chromium browser, then run
`python3 scripts/check_live.py`. It covers two sessions observing a shared
heartbeat, run isolation, the seven adapters, self-sampling, mobile width,
keyboard graph inspection and a socket reconnect. ExUnit independently checks
that restarting the journal changes its epoch and drops the prior run.
The combined browser and journal restart scenario and a broader accessibility
and performance review remain open.

## Original delivery validation

| Gate | Status at delivery | Evidence |
|---|---|---|
| Curated catalog generation | passed | Python builder: 14 mechanism IDs, 19 scenarios, 17 laws |
| Graph endpoints/action node IDs and source hashes/excerpts | passed | `python3 scripts/verify_catalog.py`, 30 source anchors |
| JSON Schema shape | passed | Python `jsonschema` against `priv/catalog/schema.json` |
| JS syntax | passed | `node --check assets/js/workbench.mjs` |
| Standalone interaction smoke | passed | Chromium/Playwright: 14 cards, scenario, seek, separate node inspector, source selector, law expansion, mode switch, mobile document width |
| Visual review | passed for sampled preview states | desktop and mobile screenshots inspected; intentionally scrollable graph |
| Elixir/OTP dependency solve and `mix.lock` | not run | runtime/toolchain unavailable in creation environment |
| Compile, formatter, ExUnit/StreamData | not run | sources/tests supplied; first-run gate |
| Credo, Dialyzer, ExDoc and bundling | not run | configured, not certified |
| Actual Phoenix/LiveView behavior and real OTP commands | not run | implementations and tests supplied; must run in target environment |
| Security, performance and accessibility comprehensive audit | not run | local-only spike, targets below; not production acceptance |

The standalone preview is not a running Phoenix app. Browser smoke tests loaded the same HTML through Playwright `set_content` because the container browser blocked `file://` navigation. The file is self-contained with no external assets required for its UI; external GitHub links require a network. No claims about actual Elixir execution are based on that preview. A real app browser test is mandatory once compilation succeeds.

## First-run sequence

```sh
mix local.hex --force
mix local.rebar --force
mix deps.get
mix format
python3 scripts/build_catalog.py
python3 scripts/discovery.py --output priv/catalog/discovery.json
python3 scripts/build_preview.py
python3 scripts/verify_catalog.py
mix compile --warnings-as-errors
mix test
mix credo --strict
mix dialyzer
mix assets.setup
mix assets.build
mix docs
```

Do not change laws or weaken tests to force a green result. Fix actual findings and regenerate exact source anchors after formatting or editing anchored files. Preserve the actual resolved `mix.lock` from the baseline; only update it after a genuine dependency resolution. Verify `mix phx.server`, open `localhost:4000`, and execute the demo route in [Start](01_start.md). CI will initially require formatter and dependency bootstrap. The supplied CI should be treated as a gate to satisfy, not a claim it already ran.

## Test inventory

| File | Intended acceptance |
|---|---|
| `test/tax/core_test.exs` | property-based admission, independent negative predicate, uncertainty, fence guard, all curated scenarios, Raft/Paxos expected values, bounded limits, cursor determinism |
| `test/tax/catalog_test.exs` | IDs, references, exact anchor hashes/excerpts, deterministic candidate extraction |
| `test/tax/runtime_test.exs` | actual GenServer state probe, concurrent local callers, allowlisted adapters, journal run filter and explicit eviction |
| `test/tax_web/workbench_live_test.exs` | mount, curated scenario/route intent, ignored unsupported actions |
| `scripts/check_preview.py` | JS/browser interaction for the generated offline preview |

## Acceptance scenario matrix

| ID | Scenario | Independent oracle / expected observation |
|---|---|---|
| UX-01 | select every card, inspect each node | stable IDs, no missing descriptor, source link matches bundled lines |
| UX-02 | seek backwards after inspect | execution cursor moves; inspected node remains independent |
| UX-03 | switch model to real / observe | clear provenance; no modeled green law badges in observed mode |
| MOD-01 | admission property and bounded BFS | all generated valid states respect capacity/uniqueness; deliberate bad state fails predicate |
| MOD-02 | timeout, deny retry, confirm | no additional attempt; evidence required for done |
| MOD-03 | stale epoch and payload conflict | state unchanged; one modeled committed effect |
| MOD-04 | split election then new term | one leader in term 2; no second vote per voter |
| MOD-05 | Paxos higher ballot | X remains chosen even when Y proposed |
| MOD-06 | prepared 2PC timeout | participant remains prepared; decision only on delivery |
| OTP-01 | local concurrent acquire | independent ledger snapshot never exceeds capacity |
| OTP-02 | restart fixture | different child PID, no restoration claim |
| OTP-03 | registry/task/pubsub | exact matched local result / key / message or explicit failure |
| OBS-01 | journal exceeds capacity | retention bounded, eviction metadata, filtering scoped to run |
| OBS-02 | two clients follow heartbeat | both see retained shared events, no browser-origin ownership claim |
| OBS-03 | self sample then poll | actual mailbox length recorded once; poll itself does not append |
| OBS-04 | journal restart / client reconnect | reset epoch and cursor; no claim of continuity (future test) |
| SAFE-01 | malformed actions | ignored/rejected; no atom creation or arbitrary dispatch |
| DOC-01 | source edit + format | stale hash fails validator; regenerate exact snippets |

## Definition of a credible spike

All BEAM gates pass on the intended environment; the real command/observe path works end-to-end; model-only states are clearly labeled; no unauthorized execution; source anchors are exact; the user can navigate from law to source and actual sampled evidence without confusion. Performance targets are hypotheses until measured. Public release additionally requires documented security controls, dependency review, accessibility audit, load measurement and lifecycle fault tests. The app is not ready to publish to Hex or deploy merely because this archive exists.
