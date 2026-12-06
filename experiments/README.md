# Feasibility experiments

These are intentionally separate from the Tax runtime dependency graph. They are
not production integrations and do not turn declared or modeled records into
observations. See [maintainer handoff](../HANDOFF.md) for actual verification.

- `formal/`: `python3 scripts/formal_probe.py` regenerates a two-client,
  one-permit composition, its exhaustive Python result, and ExTLA 0.6.0
  source for the same atomic actions. Timeout retains the permit. Only explicit
  confirmation releases it. The guard-removal mutant violates capacity in two
  starts. The original Tax laws are unchanged. In a **separate** scratch Mix
  project use `{:extla, "== 0.6.0"}`, copy `formal/spec.ex` into `lib/`, run
  `mix deps.get`, `mix extla.check TaxFormal.Safe` and
  `mix extla.check TaxFormal.Mutant`. Expected: safe finite result, mutant
  shortest capacity counterexample. ExTLA compilation/actual check not run.
  API reference: [Hex 0.6.0 README](https://hex.pm/packages/extla/0.6.0/files).
- `held_out/`: authored separate miniature Elixir project and labels. The
  benchmark deliberately includes decoys and dynamic calls. No external repo
  or human timing is claimed. Run `python3 scripts/check_discovery.py`.
- `foundry/`: `python3 scripts/foundry_projection.py` regenerates an experimental
  declared input and graph/sequence projection preserving role bindings and
  atomic groups. This is a local proposed adapter contract, not an upstream
  Foundry schema or a completed workbench import.
- `../scripts/peer_fixture.exs`: opt-in two local OTP peers, each with an
  isolated ledger. Run `MIX_ENV=test mix run scripts/peer_fixture.exs`. Fixed
  sequence: start A/B, acquire A/B independently, probe, stop A, probe B.
  A's state after failure is unknown. No real cluster, partition simulation,
  distributed consensus, persistence, or arbitrary remote execution is implied.
  Inspect the [OTP peer API](https://www.erlang.org/doc/apps/stdlib/peer.html)
  and test on both target OTP releases. This experiment has not run here.
