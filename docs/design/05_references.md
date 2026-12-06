# TAX-SPEC-005 — References and provenance

## Supplied design materials

The following materials were supplied with the task and inspected. Tax is a new authored implementation and does not bundle or claim authorship of the supplied archive.

- `00010_todays_first_gpt_enhanced(1).md` — Foundry design language, canonical system model, typed mechanism roles/relations, laws/assumptions/obligations, projections, trace semantics, reusable engineering knowledge and implementation assurance. Tax inherits the common projection substrate, evidence distinction, and stable identities; it does not implement the complete Foundry designer/compiler/harness.
- `00001_look_at_up_two_dirs_20261203_beam_failure_taxonomies_0120_and_0150_this_was_the_followup_gpt.md` — pure Elixir models, explicit atomic groups, separate identity and authority scopes, ExTLA feasibility and independent conformance gates. Tax's local model and future adapter seam follow these constraints.
- `beam_failure_taxonomies(1).zip`: `raft_leader_election_split_vote_safety.html`, `single_decree_paxos_quorum_promises_value_adoption.html`, `two_phase_commit_2pc_the_uncertainty_window.html`, `otp-execution-boundary.html`, and `beam-execution-boundary-stack.html`. Reference visual language: scenario controls, animated current/visited transition edges, independent inspection, compact dark state cards, local observation / proven / unknown / protocol action tiles. Tax adapts these conventions to one LiveView workbench with a reusable graph contract. The distributed model code is a new deliberately limited abstraction; it is not a verified translation of all reference HTML states.

## Direct dependencies

Stable release constraints selected from public Hex package version listings consulted December 5, 2026 (HST). These are the newest stable releases shown by the consulted listings; freshness of search caches varies. A real solver has not run. Compatibility and transitive dependencies are **not** certified. `mix.lock` must be generated from actual dependency resolution. The minimum Elixir requirement is `~> 1.20`, and the target OTP 28 is compatible with the documented Elixir 1.20 range (27–29).

| Direct package | Constraint | Source |
|---|---|---|
| phoenix | `~> 1.8.17` | https://hex.pm/packages/phoenix/versions |
| phoenix_live_view | `~> 1.2.15` | https://hex.pm/packages/phoenix_live_view/versions |
| phoenix_html | `~> 4.4.0` | https://hex.pm/packages/phoenix_html |
| phoenix_pubsub | `~> 2.4.1` | https://hex.pm/packages/phoenix_pubsub/versions |
| bandit | `~> 1.15.0` | https://hex.pm/packages/bandit/versions |
| plug | `~> 1.20.4` | https://hex.pm/packages/plug/versions |
| jason | `~> 1.4.5` | https://hex.pm/packages/jason/versions |
| telemetry | `~> 1.4.2` | https://hex.pm/packages/telemetry/versions |
| esbuild | `~> 0.10.1` | https://hex.pm/packages/esbuild |
| ex_doc | `~> 0.40.4` | https://hex.pm/packages/ex_doc/versions |
| credo | `~> 1.7.19` | https://hex.pm/packages/credo/versions |
| dialyxir | `~> 1.4.8` | https://hex.pm/packages/dialyxir |
| stream_data | `~> 1.4.0` | https://hex.pm/packages/stream_data |
| lazy_html | `~> 0.1.14` | https://hex.pm/packages/lazy_html/versions |

The esbuild binary version in config is a separate proposed pin, not a claim of latest binary release. The GitHub URL is the requested intended repository, not evidence of an existing deployment. Sources must be reviewed for licensing and current advisories before publication.

## Further engineering references (design reading, not additional implemented dependencies)

- Elixir compatibility: https://elixir.hexdocs.pm/compatibility-and-deprecations.html
- OTP design principles and `gen_statem`: https://www.erlang.org/doc/system/design_principles.html and https://www.erlang.org/doc/apps/stdlib/gen_statem.html
- Elixir GenServer/Supervisor/Task/Registry: https://hexdocs.pm/elixir/GenServer.html, https://hexdocs.pm/elixir/Supervisor.html, https://hexdocs.pm/elixir/Task.Supervisor.html, https://hexdocs.pm/elixir/Registry.html
- Phoenix LiveView hooks and lifecycle: https://hexdocs.pm/phoenix_live_view/js-interop.html
- Telemetry: https://hexdocs.pm/telemetry/
- Raft: Ongaro and Ousterhout, *In Search of an Understandable Consensus Algorithm*, https://raft.github.io/raft.pdf
- Paxos: Lamport, *Paxos Made Simple*, https://lamport.azurewebsites.net/pubs/paxos-simple.pdf
- Unmesh Joshi, *Patterns of Distributed Systems*, https://martinfowler.com/articles/patterns-of-distributed-systems/
- ExTLA: https://hex.pm/packages/extla (evaluate, not included in v1)
- ELK layout: https://www.eclipse.org/elk/ (evaluate, not included in v1)

These reading links are proposed references. No claim of exhaustive literature survey, formal verification, or successful runtime integration is made. Verify exact library APIs during first-run implementation.
