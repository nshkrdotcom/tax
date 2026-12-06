# Start here

Tax is a spike for **machinery-oriented comprehension**: a developer should be able to enter a repository at a meaningful engineering construct (a state owner, retry boundary, quorum, supervisor or effect) and move between the construct's explanation, source realization, behavior, and evidence. This is not a source-code editor or a general model checker.

## Two ways to evaluate it

1. **Immediate UX evaluation:** open `preview/index.html`. It bundles the production-intended renderer, logo, CSS, catalog and fixture data. It works without an Elixir installation or network access. The top bar says `OFFLINE PREVIEW`. Runtime actions are disabled; illustrative frames and their labels are not results from the BEAM. The preview is intentionally unable to report any passed law.
2. **Run the skeleton:** install Elixir 1.20+ (within 1.x) and compatible OTP; the recommended development matrix is OTP 28 and Elixir 1.20.5. From the root of this repository:

```sh
mix local.hex --force
mix local.rebar --force
mix deps.get
mix format
python3 scripts/build_catalog.py
python3 scripts/build_preview.py
mix assets.setup
mix assets.build
iex -S mix phx.server
```

Open `http://localhost:4000`. Use a loopback hostname (not a public address). The first run is an acceptance gate: the repository was assembled in an environment without Elixir/OTP, so dependency resolution, compilation and BEAM-side tests have not yet been exercised. Run [the validation sequence](11_validation.md) before accepting it. Commit the resolved `mix.lock` after reviewing dependency advisories. Formatting changes source anchors, hence the regeneration step.

## A deliberate five-minute demonstration

| Moment | Action | Expected experience / evidence |
|---|---|---|
| 1 | Open Bounded admission; choose Saturation; step or play | Two keys acquire permits; third is rejected; release allows acquisition. Inspect the rejected node separately from playback. |
| 2 | Expand CAP-1 and CAP-2; open Source | See a mathematical statement, assumptions, derivation, exact local source snippet and file hash. |
| 3 | Check bounded model | A finite explorer evaluates predicates for the declared action alphabet and depth; result is not implementation proof. |
| 4 | Run real command | A fresh GenServer runs the same curated sequence; retained observations have a separate run ID and actual local state snapshots. |
| 5 | Switch to Observe live; open another browser tab | The application ledger was already running before the browser arrived; heartbeat acquire/release records appear every 2.5 seconds. Both tabs see the same retained observations. |
| 6 | Select GenServer or Supervisor | Understand process state ownership versus restart lifecycle, and run the isolated restart experiment. |
| 7 | Select gen_statem / uncertainty | See timeout as lack of knowledge; retry is denied; a fixture supplies evidence. No actual external effect is implied. |
| 8 | Select LiveView / self-inspection and sample | Observe this actual LiveView's mailbox length at its input handler; no arbitrary message capture. Select Observation journal and sample its retention metadata. |
| 9 | Select Raft, Paxos and 2PC | Explore bounded textbook abstractions. Their mode is model only, not a distributed cluster. |

When the cursor moves, the graph highlights the declared node for that frame. Selecting a different node only changes the inspector. Return to execution cursor re-aligns the two. In Observe, the history cursor may be pinned while more observations arrive; follow live returns to the newest retained record.

## CLI parity

```sh
mix tax.catalog
mix tax.catalog quorum
mix tax.model raft
mix tax.check admission 4
mix tax.run genserver saturation
mix tax.run delivery timeout
mix tax.match lib/tax/runtime/ledger.ex
```

CLI commands start their own application VM. They do not automatically connect to the web server's journal. For an existing web VM started with IEx, `Tax.Runtime.Experiments.pulse()` operates the shared lab in that VM. This distinction is intentional: local process names are not global identities.

## What to review first

Start with [experience](02_experience.md), then [architecture](03_architecture.md) and [machinery contract](04_machinery_contract.md). The runtime machines in `docs/design/02_runtime_machines.md` are the implementation reference. The [catalog](10_catalog.md) enumerates every supported card and explicitly distinguishes executable models, real adapters and walkthroughs. The [validation guide](11_validation.md) lists gates that remain unexecuted.
