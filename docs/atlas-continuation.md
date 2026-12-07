# Atlas continuation (00020)

This tree continues the stabilized `2034e4d` handoff. It is a development
candidate, not a release-certified build. The separate `00020_handoff.md`
records the pre-QC delivery. The separate `00030_handoff.md` records the
current host verification and remaining implementation work.

## Normal entry points

- `/` and `/atlas`: system overview, drill to `/atlas/lab/lab.controller`.
- `/mechanisms/:id`: unchanged original workbench; its catalog, discovery
  and reducer exports were regenerated during the 00030 host QC pass.
- `TAX_LAB=1 mix phx.server`: fixed local lab operations, no remote evaluator.
- `preview/atlas.html`: shared offline renderer, declared topology; the explicit
  Lab walkthrough is illustrative and has no mutation transport.
- `Capture.emit/6`, `Capture.read/0`, `Capture.page/3`, `Capture.frame_at/4`:
  bounded producer-sequenced capture, selected prefix and scoped paging.
- `Evidence.project/3`: independent point sample and retained owner-report
  projections, L1–L7 scoped checks, no universal guarantee.

The descriptor and standalone atlas preview can be regenerated with Python:

```sh
python3 scripts/build_atlas.py
python3 scripts/build_atlas_preview.py
python3 scripts/check_source.py --write
python3 scripts/check_source.py
```

The 00030 host QC pass regenerated the catalog, AST index and reducer exports.
Full generation requires Elixir/OTP/Mix, locked dependencies and
`python3 scripts/regenerate.py` (then `--check`). Do not downgrade the AST index
or fabricate reducer frames. After formatting or source fixes, regenerate.

Run the added static and content-renderer checks with Playwright Chromium:

```sh
python3 scripts/check_atlas.py
python3 scripts/check_atlas_renderer.py
```

`TAX_PREVIEW_CONTENT=1` is a weaker content-only fallback when direct-file
navigation is unavailable. The source-renderer test uses synthetic frames and
an explicit synthetic command ID in an insecure content-only context. Neither
is a real owner/LiveView acceptance test.

Run `scripts/check_atlas_live.py` while the opted-in local endpoint is running;
stop it before `scripts/check_atlas_lifecycle.py`, which owns port 4000 and a
private temporary storage directory. The latter uses a fixed stdin-only host
fixture for independent actual-owner assertions and stale/capture-restart
checks. No diagnostic operation is exposed through browser routes.

## 00040 continuation

The 00040 candidate begins at `365026560d77497b4e29e8bba644589ec6182d09`.
The current checkout is not release-certified. Normal lab command dispatch now
returns a run/readiness acknowledgement context, keeps sanitized rejected intent
history, and independently reads back selected owner outcomes. Fixed test-only
lost acknowledgement and storage fault seams exercise actual owners, not browser
commands. The capture retains bounded, matching independent samples at unchanged
positions; replay never fills missing history with a later live sample. Collector
loss is separate from producer sequence gaps. The renderer waits for fresh owner
context after a reset acknowledgement, exposes collapsed boundaries, measured
subsystem totals, sample gaps and AST evidence with exact byte checks. Playback
is currently limited to the explicitly illustrative walkthrough.

The separate 00040 handoff is the verification and remaining-work ledger. The
last genuine AST, machinery catalog and reducer exports remain from the 00030
revision if Mix is absent. Inspect `MANIFEST.json` for the current/retained
revision distinction. Do not publish or waive strict validation on that basis.
On the compatible host, run the chapter 12 suite and the isolated, test-only
negative controls (`python3 scripts/check_lab_mutants.py`). No mutant is applied
to the delivered source tree. Review exact failures before acceptance.
