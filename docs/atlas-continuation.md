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
  and reducer exports were regenerated during the 00090 host QC pass.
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

The 00090 host QC pass regenerated the catalog, AST index and reducer exports.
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

## 00060 continuation and 00070 host verification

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
are authored illustrations with no law verdicts or runtime metrics. The
separate 00070 handoff records the host suite and measured lifecycle probes. The host pass refreshed the catalog, AST index, reducer
frames, legacy preview, and atlas artifacts. Inspect `MANIFEST.json` for the
current revisions and regenerate after changes to the mapped inputs.


## 00080 implementation and 00090 host verification

The 00080 implementation adds bounded dynamic-owner views, retained lifecycle
and command observations, contextual navigation and realization links, and
additional illustrative cases. The 00090 handoff records the current host
checks and remaining product behavior. The manifest records the regenerated
catalog, AST index, reducer exports, and atlas revisions.

## 00100 implementation candidate

The 00100 working tree extends observed Lab boundaries, retained incarnation
positions, command outcome joins and readbacks, contextual graph selection and
source navigation, and authored walkthroughs. Its Python-only atlas artifacts
are regenerated from the current inputs. The genuine 00090 machinery catalog,
AST discovery, reducer export and legacy preview are preserved; they are not
current implementation exports. The manifest records this mismatch. Run full
regeneration and host checks with the locked BEAM toolchain before treating
these paths as verified. See the separate 00100 handoff for results and limits.
