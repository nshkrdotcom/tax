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
mix format --check-formatted
python3 scripts/regenerate.py
mix compile --warnings-as-errors
mix test
mix credo --strict
MIX_ENV=test mix dialyzer
mix assets.build
mix phx.server
```

Check the four section links, each machine tab, browser back/forward, cinema playback and supervision views, and the atlas and workbench live actions. `test/tax_web/visualization_test.exs` adds route/static-asset coverage. Regeneration synchronizes the source inventory, AST discovery index, reducer export, and offline previews. Cinema-generated atlas address copies refer to the standalone document.
