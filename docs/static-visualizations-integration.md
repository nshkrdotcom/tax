# Static visualization integration

The supplied standalone documents are stored unmodified in `priv/static/visualization-assets/`. They are served by the existing `Plug.Static`, with no new dependency or build step. Their filenames are shortened only for stable URLs.

| App route | Experience |
| --- | --- |
| `/` | 00211 execution cinema and supervision (featured, full remaining viewport) |
| `/visualizations` | Machine visualization tabs; defaults to OTP execution boundary |
| `/visualizations/otp-execution-boundary` | OTP execution boundary |
| `/visualizations/beam-execution-boundary-stack` | BEAM execution-boundary stack |
| `/visualizations/raft` | Raft leader election / split vote |
| `/visualizations/paxos` | Single-decree Paxos |
| `/visualizations/two-phase-commit` | Two-phase commit |
| `/atlas` | Existing dynamic Living Codebase Atlas (all prior nested routes unchanged) |
| `/mechanisms/:id` | Existing dynamic Machinery Workbench (all mechanism IDs unchanged) |

The new controller uses a fixed allowlist, a shared Phoenix root navigation and a sandboxed iframe (`allow-scripts allow-downloads`, without same-origin privileges; the cinema can still export its review packet). The static documents have their own viewport, styles and scripts; they are not reimplemented as LiveView components and are not presented as current runtime observations. No LiveView socket is needed for the static routes. The tab links are normal page navigations, so choosing a different document starts a fresh instance rather than preserving an in-memory playback cursor. The existing dynamic session lifecycle remains unchanged; navigating away from a LiveView disconnects that view as before. Existing root atlas URLs with atlas context parameters redirect to `/atlas` with the original query string. A bare `/` is now the cinema by design.

## Host validation

Use the existing locked Elixir/OTP toolchain:

```sh
mix setup
mix format
python3 scripts/regenerate.py
mix test test/tax_web
mix phx.server
```

Check the four section links, each machine tab, browser back/forward, cinema playback and supervision views, and the atlas and workbench live actions. `test/tax_web/visualization_test.exs` adds route/static-asset coverage. The integration environment did not have Elixir or Mix; the existing reducer-exported frame and AST discovery artifacts are retained rather than faking a new export. The Python-generated atlas descriptor, offline HTML previews and source inventory are refreshed using those existing inputs. Full `scripts/regenerate.py` on the host is needed to synchronize the catalog implementation revision and AST discovery index with the modified web code, before running the repository's full QC gates. No runtime evidence is claimed by the static documents. Chromium content-only smoke checks exercised the original six documents inside sandboxed frames with no page errors. Actual localhost navigation was blocked by the environment, so Phoenix routing, live actions, download and clipboard permissions, and history navigation still need host QC. Cinema-generated atlas address copies refer to the standalone document, which is intentionally preserved as-is.
