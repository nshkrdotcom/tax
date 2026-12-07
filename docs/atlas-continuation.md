# Atlas continuation

This tree continues the stabilized `2034e4d` handoff. It is a development
candidate, not a release-certified build. The separate `00020_handoff.md`
records the earlier delivery. The separate `00050_handoff.md` records the
latest successful BEAM host verification and remaining implementation work.
The separate `00060_handoff.md` records the subsequent partial implementation
and the actual verification limitations for that delivery.

## Normal entry points

- `/` and `/atlas`: system overview, drill to `/atlas/lab/lab.controller`.
- `/mechanisms/:id`: unchanged original workbench; its catalog, discovery
  and reducer exports were regenerated during the 00050 host QC pass.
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

The 00050 host QC pass regenerated the catalog, AST index and reducer exports.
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

The separate 00040 handoff records the implementation delivered for host QC.
The 00050 host pass compiled and verified that delivery, refreshed the derived
artifacts, and updated the remaining-work ledger. Inspect `MANIFEST.json` for
artifact revisions. Run the chapter 12 suite and the isolated, test-only
negative controls (`python3 scripts/check_lab_mutants.py`) on a compatible host.
The mutation harness applies changes in private copies of the checkout.

## 00060 continuation (host-limited)

The new delivery is not a completed chapter 12 acceptance. The sampler offers
at most one pending notification per armed view, with a 128-view credit cap.
The browser requests a fresh sample on a read-only watchdog and does not resend
commands. Frame and export JSON are checked against 1 MiB and 5 MiB budgets
respectively; these are application payload limits, not measured WebSocket
wire or mailbox limits. Oversize samples are unavailable, never silently
truncated. Capture acknowledges uncertainty and retains bounded loss summaries.
Retained metric series use independent samples at or before the selected
position, separated by incarnation, and do not manufacture intermediate values.

The renderer adds server-patched navigation, retained playback, camera history,
selected-row workflows, time/position axes and lens/spotlight controls. Offline
walkthroughs add stale authority, capacity and replacement uncertainty; they
are authored illustrations with no law verdicts or runtime metrics. All live
behavior, including actual LiveView patch ordering and slow-client recovery,
requires the compatible host checks in the separate handoff.

The catalog, AST index, reducer frames and legacy preview remain byte-identical
to the 00050 host outputs because Mix was unavailable. The manifest explicitly
marks the legacy revision as not matching the new implementation. Only the
Python-derived atlas descriptor, its preview and source inventory are refreshed.
The complete two-pass regeneration and strict BEAM checks remain mandatory.
