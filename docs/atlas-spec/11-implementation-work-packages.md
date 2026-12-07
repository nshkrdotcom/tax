# 11 — Implementation sequence and repository change map

## Approach

Use small reviewable commits. The first checkpoint must show the application map, linked scales and exact source navigation against the real checkout, with visibly illustrative frames for not-yet-wired runtime. Do not build a general instrumentation platform before the UX can be evaluated. Then wire actual Tax.Self, then actual lab, then replay/persistence and final quality gates. Keep one renderer and no dependencies unless specifically justified. Never overwrite or reapply a completed baseline. Preserve old cards, models, laws, tests, dependency lock and local-only boundary.

| Package | Work / gap IDs | Runnable exit gate |
|---|---|---|
| W0 preflight | clean revision, toolchain, artifact verification; record actual environment; preserve baseline | A01 baseline sanity; run missing gates on receiving host, no unsupported pass claim |
| W1 descriptor/source seam | G02,G05,G06,G08,G11,G25: curated manifest all subsystems, IDs/aliases/ports/edges, exact anchors and Git location resolver, lean frame and fixture fold | A02,A04; graph/source negative tests, origin normalization, source index and reverse links, fixture reducer tests |
| W2 atlas UX | G01,G03,G04,G06,G19,G20,G22–24: root overview, circuit/interior/sheet, spotlight, search, source page, timeline and all widget shapes, fixture and old routes | A01,A03,A04; review desktop/tablet/phone and actual local source links; no fixture mutation |
| W3 live Tax.Self | G01,G07–11,G22: actual root/supervisor/ledger/journal/task/service/session samples, physical mapping, coalesced frame push, source and metrics; no broad trace | A05,A06,A10,A11; live application overview and two clients, read-only probes and alias tests |
| W4 actual lab | G09,G12–16,G19,G21: shared controller/tree, Pool, Store, Channel, Worker A/B, volatile profile, typed command, independent barriers, S01–06,S09 | A06–08,A12,A14; actual processes drive same UI, test exact guards and old run cancellation distinction |
| W5 capture and persistence | G17,G18,G20,G21,G27: bounded capture and history, scoped replay, synced-file profile, S07/S08, export, journal epoch/quality | A09,A11,A13,A14; actual trace replay, independent restart/cap/gap and mutation checks |
| W6 coverage/polish/release | G23–26: complete source association and widget coverage, regenerate, full host gates, visual/AT and performance review | A01–A17, all required gaps closed or explicitly not released |

W1 lean contract has no live collector rewrite. W2 uses fixture baseline and 5–8 variants only, reuses same shape. Actual source and static topology work even if Lab does not exist yet, marked planned nodes. W3 is independently useful even if Lab incomplete. Do not add new protocol cards simply to increase count. W4 add capture-ready normalized event seam, only needed fields first; W5 implements capture baseline/prefix and replay. Actual Lab live overlay works without historical reconstruction until W5. At no point imply fixture mode is runtime validation.

## File-level changes

All new paths below are proposals. Keep modules small and adapt names if equivalent responsibilities remain clear. Existing files listed as preserve/extend do not require wholesale rewrite.

| Path | Action and dependency |
|---|---|
| `scripts/build_catalog.py`, `priv/catalog/machinery.json` | preserve existing templates/anchors; move repo/ref resolution out of semantic digest and replace hardcoded main links via location sidecar |
| `scripts/build_atlas.py`, `scripts/source_locations.py`, `priv/catalog/atlas-curated.json` | add manually authored graph/source mapping, deterministic graph generator + exact anchor validation and Git resolver; source location metadata separate |
| `priv/catalog/atlas.json`, `priv/catalog/atlas.schema.json` | add generated graph and maintained schema; all nodes/edges/capabilities/layout/refs; include codebase coverage list |
| `scripts/verify_catalog.py`, `scripts/check_source.py`, `scripts/regenerate.py`, `MANIFEST.json` | extend validation/manifest/order; no content hash cycle; two-pass byte identity of semantic artifacts; location sidecar excluded or pinned explicit ref |
| `lib/tax/knowledge/catalog.ex`, `discovery.ex` | preserve existing API, add association lookup/review links through Atlas, no semantic auto-promotion |
| `lib/tax/knowledge/atlas.ex`, `source_links.ex` | add immutable graph lookup/source metadata/reverse association search, safe location resolver |
| `lib/tax/core/inspection_frame.ex`, `frame_reducer.ex` | add pure types/fold/projection; fixture first, real records W4/W5; no raw handles |
| `lib/tax/core/projection.ex` | preserve workbench/3, add atlas projection or delegate to InspectionFrame; add location metadata for legacy source links |
| `lib/tax/core/{admission,delivery,fence,model,session,inputs,explorer,comparison,preview,raft,paxos,two_phase}.ex` | preserve semantics; reuse or wrap compatible pure logic, don't mutate legacy laws to fit new lab |
| `lib/tax/instrument.ex`, `lib/tax/self.ex` | metadata/snapshot/events/command facade, explicit adapter map; read-only Self |
| `lib/tax/runtime/{ledger,experiments,run,run_worker,delivery}.ex` | targeted runtime hooks and ephemeral registration; preserve old pulse/cancel/comparison/manifest behavior |
| `lib/tax/runtime/{journal,observe,local_observation}.ex` | preserve legacy APIs/limits, add atlas event scope, read-only metadata, loss counters, capture and PubSub notification without changing legacy export |
| `lib/tax/runtime/{sampler,atlas_stream,atlas_capture}.ex` | add bounded shared sampler, notification coalescing, scoped capture; avoid new process for pure projection |
| `lib/tax/lab/{supervisor,controller,run_supervisor,pool,store,store_logic,channel,worker,scenarios,instrument}.ex` | add W4 actual isolated runtime + W5 storage, barriers, reset, command guards; Authority pure facade if needed, no second mutable epoch owner |
| `lib/tax/application.ex`, `config/{config,dev,test,runtime,prod}.exs` | development Lab by default, explicit run reset, local loopback, test temp dirs, supervision ordering; no auto-recovery or public controls |
| `lib/tax_web/router.ex`, `lib/tax_web/live/atlas_live.ex` | root/atlas routes, shell and ViewContext, descriptor/frame/trace/source endpoints through LiveView, read-only navigation |
| `lib/tax_web/live/workbench_live.ex` | legacy card routes preserved, source link/atlas backlinks, sanitized registration/hooks; retain same-card/no-op and disposable worker cancellation |
| `lib/tax_web/components/layouts.ex`, `lib/tax_web/endpoint.ex` | minimal layout and safe app/connection metadata; preserve CSRF/local endpoint |
| `assets/js/app.js`, `assets/js/workbench.mjs`, `assets/css/app.css` | add atlas hook; extract shared keyed renderer primitives, focus and connection behavior, reuse visual vocabulary; no duplicate handlers |
| `assets/js/atlas/{entry,graph,timeline,inspector,source,resources,controls,state}.mjs` | add view modules after shared bundling parity; pure renderers and validated intent, one context |
| `scripts/build_preview.py`, `preview/index.html`, `preview/frames.json` | retain legacy preview; add atlas offline `preview/atlas.html` and illustrative frames from pure fixture fold; embed single inline esbuild IIFE, no network/imports from file:// |
| `scripts/evidence_store.py` | preserve legacy archive format; composite manual download separate |
| `test/tax/{atlas_descriptor,source_links,frame_reducer,self,sampler,lab,lab_capture,lab_store}_test.exs` | add focused tests and actual barrier integration; mutation tests, no sleep correctness |
| `test/tax_web/atlas_live_test.exs` | add route, mode, source, selection, action validation, lifecycle; extend existing legacy lifecycle tests |
| `scripts/check_atlas.py`, `scripts/check_atlas_live.py`, `scripts/check_atlas_lifecycle.py` | add offline and actual Phoenix/Chromium walkthroughs, fixture+live parity, two clients, narrow view, restart/cap/error |
| `README.md`, `HANDOFF.md`, ExDoc menus/packaging | describe atlas/default root, limitations, actual release ledger; do not copy old pass to new code; include new spec and generated artifacts in package as appropriate |

## Generator and build order

Format tracked source; generate legacy catalog, trusted AST snapshot, curated atlas with validated anchors and semantic revision; export canonical legacy model frames and atlas illustrative fixture frames through BEAM pure reducers; bundle shared renderer with existing esbuild; generate offline pages; verify catalog, graph, source, preview parity; write source inventory; repeat two passes and compare bytes, rollback on failure. Preserve `ast-v1` and no-BEAM fallback policy. Location metadata resolves after semantic hashes; do not hash current Git HEAD into tracked output and cause commit loops. Tests pass explicit ref inputs. New graph anchors for modules not yet created are planned-only and not linkable until implementation. Update count assertions for added lab-specific templates separately, preserve original 14 IDs and 19 scenarios.

## Definition of done per work package

Record commit, toolchain, descriptor/catalog ref, files touched, gap IDs and gates, actual test output, visual review, known limitations and pending checks. Status vocabulary `not_started`, `implemented_pending_validation`, `passed_in_named_environment`, `failed`, `not_applicable` with rationale. Reject decorative live badges, unhooked actions, invented source or fake metrics. Review all primary widget bindings and coverage additions as each owner lands. W2 review is mandatory before W4; W6 host gate is mandatory before release. If Mix absent do not substitute fixture output for runtime tests. If a test fails, fix the underlying issue without weakening guard or evidence semantics. No arbitrary codebase discovery work until this reference atlas is complete.
