<p align="center">
  <img src="assets/tax.svg" width="200" height="200" alt="Tax: the coordination toll, a hexagonal distributed circuit and precision balance" />
</p>

<h1 align="center">Tax</h1>
<p align="center"><em>The machinery is the interface.</em></p>
<p align="center">
  <a href="https://github.com/nshkrdotcom/tax"><img alt="GitHub" src="https://img.shields.io/badge/GitHub-nshkrdotcom%2Ftax-364652?style=flat-square&amp;logo=github" /></a>
  <a href="https://github.com/nshkrdotcom/tax/blob/main/LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-829c89?style=flat-square" /></a>
</p>

Tax is a local-first, evidence-aware engineering workbench for Elixir and OTP. It makes a codebase intelligible through the mechanisms it realizes, not just through files, functions, and call graphs. Select machinery; inspect its semantics, laws, and source; step through a bounded model; run an actual local experiment; or watch a mechanism that is already running. The same visual vocabulary connects those activities without pretending they are the same kind of evidence.

The name is a nod to the unavoidable tax of distributed systems: coordination, uncertainty, identity, state ownership, time, and recovery. Pay that cost explicitly. See where it enters the system and what guarantees it buys.

## Status: living codebase atlas implementation candidate

The new root view is a curated, multiscale map of the actual Tax codebase.
It adds exact source excerpts and Git provenance, a shared read-only runtime
sampler, a bounded retained-prefix capture and an opt-in fenced-work laboratory.
The original 14 mechanism workbenches remain under `/mechanisms/:id`.

The baseline workbench had recorded local verification on Elixir 1.20.5 / OTP
29. That result does not verify this implementation. The atlas descriptor and
offline renderer have been checked statically and through a Chromium content
walkthrough. The new Elixir code, live browser paths, persistence and legacy
regeneration need host verification. See [HANDOFF.md](HANDOFF.md) for precise
coverage, limitations and QC instructions, and [the atlas specification](docs/atlas-spec/README.md)
for the target design. The existing AST and reducer-exported artifacts are
retained at the baseline revision pending full BEAM regeneration.

Open `preview/atlas.html` for the declared-only atlas. `preview/index.html`
remains the original illustrative mechanism preview. Neither establishes actual
runtime behavior. Start with `TAX_LAB=1 mix phx.server` to opt in to the lab in a
local development VM; navigation alone never starts a run.

## Experience

- **Explore machinery, not a file tree.** Search a semantic catalog, follow related mechanisms, select a node, inspect a source anchor, or jump to the exact bundled excerpt.
- **One visual contract.** Declared edges, highlighted execution cursor, independent inspection cursor, timeline, state diffs, source and epistemic inspector. Every mechanism uses the same renderer.
- **Model.** Deterministically replay curated pure transitions, inspect the state at each cursor, evaluate local state predicates, or request finite exploration. Illustrative walkthroughs stay labeled.
- **Real command.** Execute only allowlisted fixtures using real GenServer, `:gen_statem`, Task, Supervisor, Registry and PubSub boundaries. Observe actual outcomes with a correlated run identity.
- **Observe.** Follow the shared GenServer ledger's autonomous heartbeat or sample Tax's own LiveView and observation journal. A retained sample is not a complete trace or proof.
- **Assurance.** Laws include assumptions, formulas, derivation sketches, executable predicates where implemented, and scope. A passing trace is not a universal proof; a runtime observation is not a modeled state.

## Start

Requires Elixir **1.20 or later within the 1.x series**, with a compatible OTP (27–29 for Elixir 1.20; develop on OTP 28), Hex and Rebar. No database, Docker, npm install, external AI, or cloud service is required. Python 3 is a development-time catalog/preview regeneration utility; browser testing additionally uses Playwright.

```sh
mix local.hex --force
mix local.rebar --force
mix setup
mix phx.server
```

Open [http://127.0.0.1:4000](http://127.0.0.1:4000) for the atlas. For the original workbench, open `/mechanisms/admission`, choose Saturation, step through the rejected third acquisition, and inspect CAP-1. Run the real command, then switch to Observe live. The shared ledger emits an acquire/release heartbeat every 2.5 seconds. Open a second browser tab to see the same retained observations. Select LiveView / self-inspection and sample the actual connected process. All commands are local fixtures; do not expose this developer workbench publicly.

```sh
mix tax.catalog
mix tax.catalog quorum
mix tax.model raft
mix tax.check admission 4
mix tax.run genserver saturation
mix tax.run delivery timeout
mix tax.run admission --inputs experiments/admission_inputs.json --output /tmp/tax-run.json
mix tax.match lib/tax/runtime/ledger.ex
mix docs
```

CLI commands start the application in their own VM without binding the web port, so their journal is not the running web server's journal. `mix phx.server` (or `iex -S mix phx.server`) explicitly starts the loopback endpoint. `iex -S mix phx.server` permits `Tax.Runtime.Experiments.pulse()` in the same VM as the UI. Real command mode displays the result of an allowlisted local adapter, not arbitrary shell execution. No remote code or module name is evaluated.

## Architecture

```mermaid
flowchart LR
  K[Curated machinery catalog] --> M[Pure model / laws / exploration]
  K --> P[Pure projection]
  M --> P
  A[Actual OTP adapters] --> J[Bounded observation journal]
  J --> W[LiveView session shell]
  W --> P
  P --> V[Shared SVG / DOM workbench]
  V -->|allowlisted intent| W
  W -->|finite scenario| A
  W -->|selection / seek| M
```

One Mix application, one local VM, no Ecto. Pure functions own semantics, session transitions, matching and projection. OTP processes own only meaningful temporal resources: process state, lifecycle, finite retained observations, task ownership and web connections. The renderer does not execute laws or infer causality. The knowledge base is a separate catalog of reusable mechanism descriptions, not the source of runtime truth.

```text
tax/
  assets/                 hex logo; shared CSS, JS/SVG renderer
  lib/tax/core/           pure models, reducer, projection, bounded explorer
  lib/tax/knowledge/      catalog, syntax extractor, candidate matcher
  lib/tax/runtime/        actual local OTP shells, observations, experiments
  lib/tax_web/            Phoenix endpoint, router, layout, LiveView
  lib/mix/tasks/          catalog, model, check, run, match
  priv/catalog/           generated versioned descriptors + source snapshots
  guides/                 HexDocs engineering guides
  docs/design/            normative spike contracts and delivery plan
  scripts/                deterministic regeneration and browser smoke tests
  test/                   pure, property, adapter, integration tests
  preview/index.html      standalone interactive preview (illustrative)
```

## Export the repository as text

Run `python3 scripts/export_review.py` to refresh `elixir.txt`, `support.txt`,
and `docs.txt` in `/tmp/tax`. The bundles include tracked Elixir, configuration
and tests, frontend source and tooling, and documentation. Each entry starts
with its repo-relative path. Dependencies, compiled assets, and regenerable
catalog, preview, inventory, and experiment outputs are excluded.

## Development and assurance

After editing anchored source files, regenerate the catalog before compiling or running the catalog checks. Format first because line numbers and hashes are part of the source contract. This is a development workflow, not a runtime file browser.

```sh
mix format
python3 scripts/regenerate.py
python3 scripts/regenerate.py --check
python3 scripts/verify_catalog.py
mix compile --warnings-as-errors
mix test
mix credo --strict
MIX_ENV=test mix dialyzer
mix assets.build
mix docs --warnings-as-errors
```

`mix check` defaults to `MIX_ENV=test` and runs formatting, warning-free
compilation, ExUnit, strict Credo and Dialyzer. Resolve test dependencies first
with `MIX_ENV=test mix deps.get`. Use the unchanged lock, and use dev for
`mix setup`, `mix docs --warnings-as-errors`, and the live endpoint. Install the
optional browser tools with `python3 -m pip install -r scripts/requirements-dev.txt`
and `python3 -m playwright install chromium`.

```sh
python3 scripts/verify_catalog.py
python3 scripts/check_discovery.py
python3 scripts/check_preview_parity.py
python3 scripts/check_source.py
python3 scripts/check_evidence.py
python3 scripts/check_renderer.py
python3 scripts/check_preview.py
python3 scripts/check_workbench.py
python3 scripts/check_cli.py
# While mix phx.server is running:
python3 scripts/check_live.py
python3 scripts/check_live_interactions.py
# Stop that server first: these scripts own port 4000.
python3 scripts/check_live_restart.py
python3 scripts/check_live_lifecycle.py
```

Set `TAX_CHROMIUM` to an installed Chromium executable if needed. The extended
offline check opens the generated file directly; `TAX_PREVIEW_CONTENT=1` is a
content-only fallback for hosts with a file-navigation policy. The active-run
fixture uses a local stdin barrier at an actual accepted event; no browser
fault endpoint exists. See [validation](guides/11_validation.md).

## Revisioned discovery and evidence

Select the Discovery inspector to see structural candidates and exact matched
facts. Reviews are session-local and revision-bound; acceptance is not semantic
proof. The index is a trusted developer-generated bounded source snapshot,
not an arbitrary runtime filesystem browser. Full generation uses the same module-scoped AST extractor and rules as
`mix tax.match`, with unresolved constructs reported rather than guessed. The
shipped application index is `ast-v1`. `regenerate.py --legacy-no-beam` is an
explicit preservation-only fallback for hosts without Mix and refuses to
downgrade a completed AST index.

On a real run, use Export run or the CLI `--output NEW_FILE` to obtain a bounded
manifest and its last server-published retained samples, even when the model or
shared observe mode is selected. Completion describes the command outcome, not
trace completeness. Cancel kills the local worker, not external effects. A
10-second deadline or supervisor capacity failure releases the run slot.
Selecting the current card preserves the selected session, run, cursor and
manifest. Navigating to another card/scenario abandons the selected run; export before
navigating if you want to retain it. Disconnect disables controls until an
authoritative reply or fresh mount. Journal replacement and eviction can latch
an observation gap; a pinned lost event never becomes a different event.

Archive only explicitly exported files:

```sh
python3 scripts/evidence_store.py --store evidence-local import /tmp/tax-run.json
python3 scripts/evidence_store.py --store evidence-local list
python3 scripts/evidence_store.py --store evidence-local prune --older-than-days 30
```

Use `--apply` to enact the prune. The local archive does not automatically
persist server state or imply complete trace coverage. Preserve the matching
source revision with the exported evidence. Use `get -- RUN_ID` (or
`get --run=RUN_ID`) to reopen the original bundle and `delete -- RUN_ID` to
remove it safely even when URL-safe base64 run IDs begin with `-`.
Invalid or duplicate output is rejected; choose a new CLI output filename.
A failed CLI experiment returns nonzero, even when a manifest was exported.

## Documentation

All guides are included in the ExDoc menu. The design contracts are included in the source distribution and separate document archive.

| Guide | Purpose |
|---|---|
| [01 / Start](guides/01_start.md) | Installation, commands and the demo route |
| [02 / Experience](guides/02_experience.md) | Workbench interaction and visual grammar |
| [03 / Architecture](guides/03_architecture.md) | Functional core, effect shell and OTP process ownership |
| [04 / Machinery contract](guides/04_machinery_contract.md) | Descriptors, identifiers and rendering protocol |
| [05 / Evidence](guides/05_evidence.md) | Model, runtime, correlation, uncertainty and retention |
| [06 / Laws](guides/06_laws.md) | Derivation, state predicates and independent assurance |
| [07 / Knowledge](guides/07_knowledge.md) | Traditional discovery and reviewable candidate matching |
| [08 / Implementation](guides/08_implementation.md) | Build sequence, extension recipe and future architecture |
| [09 / Operations](guides/09_operations.md) | Local-only constraints, lifecycle and performance |
| [10 / Catalog](guides/10_catalog.md) | Complete curated mechanism inventory |
| [11 / Validation](guides/11_validation.md) | Verification status, test matrix and release gates |

Design supplements: [requirements](docs/design/01_requirements.md), [runtime machines](docs/design/02_runtime_machines.md), [discovery and evolution](docs/design/03_discovery.md), [implementation backlog](docs/design/04_backlog.md), [reference and decisions](docs/design/05_references.md).

## Scope and non-goals

This spike does not automatically recover arbitrary semantics from arbitrary Elixir code, trace arbitrary remote nodes, run untrusted code, implement distributed Raft/Paxos/2PC, provide persistence, or certify implementation correctness. It intentionally establishes the machinery and evidence contract before adding those capabilities. The deterministic extractor offers candidates from trusted local AST syntax; human review is mandatory. Do not infer hidden transitions, authority, durability, or total ordering from a visual path.

## License

Tax is released under the [MIT License](LICENSE).

Copyright (c) 2026 nshkrdotcom.
