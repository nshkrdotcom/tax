# 14 — Contract examples and fixture walkthrough

All IDs and measurements below are illustrative except the explicitly identified baseline Git link. These examples are not observed runs and must never enter a live stream. Use as minimal acceptance fixtures; generate richer complete fixtures during W1/W2. Full fields/required validation are in 03, 06, 08. The snippets are intentionally compact, not separate complete schemas.

## Descriptor excerpt

```json
{
  "schema_version": "1.0.0",
  "project": {"id": "tax", "title": "Tax"},
  "catalog_revision": "sha256:example-catalog",
  "descriptor_revision": "sha256:example-atlas",
  "nodes": [
    {"id":"lab.authority","kind":"role","title":"Authority","summary":"Activated epoch owner","subsystem_id":"lab","parent_id":"lab","physical_id":"lab.store","runtime_kind":"process","ports":["activate","grant"],"source_refs":[],"template_refs":["fence"],"capabilities":["transfer_authority"],"coverage":"planned","detail_widgets":["UI31"],"layout":{"x":520,"y":90,"w":180,"h":100}},
    {"id":"lab.sink","kind":"role","title":"Sink","summary":"Effect enforcement","subsystem_id":"lab","parent_id":"lab","physical_id":"lab.store","runtime_kind":"process","ports":["write","reply"],"source_refs":[],"template_refs":["fence"],"capabilities":["restart_sink"],"coverage":"planned","detail_widgets":["UI31"],"layout":{"x":520,"y":210,"w":180,"h":100}}
  ],
  "physical_roles":[{"id":"lab.store","runtime_kind":"process","adapter_key":"lab_store","logical_ids":["lab.authority","lab.sink"],"dynamic":false,"coverage":"planned"}],
  "atomic_groups":[{"id":"lab.store.atomic","physical_id":"lab.store","members":["lab.authority","lab.sink"],"reason":"One serialized Store owner","source_refs":[]}],
  "edges":[{"id":"lab.channel.write","from":{"node":"lab.channel","port":"write"},"to":{"node":"lab.sink","port":"write"},"kind":"writes","label":"deliver request","source_refs":[],"observable_events":["store_received"],"coverage":"planned","route_hint":[[410,240],[520,240]],"boundary_notes":"Delivery is separate from commit"}]
}
```

Root, channel, other nodes, sources, capabilities and layout objects omitted from excerpt; complete generated descriptor must resolve all references and no planned-only source link until code exists. Physical Store is one identity. Add logical aliases without duplication of metrics.

## Exact baseline source link

```json
{
  "origin_https":"https://github.com/nshkrdotcom/tax",
  "commit":"0766493f9198db6f76a1a178f2fe8612d3f06088",
  "path":"lib/tax/runtime/ledger.ex",
  "start_line":31,
  "end_line":50,
  "location_status":"committed_local",
  "publication_status":"unverified",
  "url":"https://github.com/nshkrdotcom/tax/blob/0766493f9198db6f76a1a178f2fe8612d3f06088/lib/tax/runtime/ledger.ex#L31-L50"
}
```

Source association seed: `subject_kind:node`, `subject_id:runtime.ledger`, `anchor_id:ledger.owner`, `relation:implements`. Actual generator must include verified file/excerpt hashes and exact excerpt. Reverse lookup includes `template.admission`, `template.genserver`, owner, pulse guard, observer and control associations when explicitly authored. No fake GitHub link for planned `lib/tax/lab/store.ex`.

## Fixture frame excerpt (lost reply after commit)

```json
{
  "schema_version":"1.0.0",
  "frame_id":"fixture:5",
  "frame_seq":5,
  "mode":"fixture",
  "provenance":"illustrative",
  "context":{"project_id":"tax","catalog_revision":"sha256:example-catalog","descriptor_revision":"sha256:example-atlas","vm_id":"fixture-vm","subsystem_id":"lab","run_id":"fixture-run","journal_epoch":"fixture-journal","stream_id":"fixture-stream"},
  "cursor":{"pos":5,"event_id":"fixture-journal:5","head_pos":8,"follow":false},
  "consistent_cut":false,
  "instances":[
    {"logical_id":"lab.worker-a","physical_id":"lab.worker-a","physical_instance_id":"lab.worker-a","incarnation_id":"fixture-a1","runtime_status":"running","phase":"unknown","epistemic_status":"uncertain","state":{"attempt_id":"a1","job_id":"j1","epoch":1,"belief":"unknown"},"state_origin":"fixture","event_refs":["fixture-journal:5"],"quality":{"status":"fresh"},"capabilities":[{"id":"reconcile","enabled":false,"reason":"fixture_read_only"}]},
    {"logical_id":"lab.sink","physical_id":"lab.store","physical_instance_id":"lab.store","incarnation_id":"fixture-store1","runtime_status":"running","phase":null,"epistemic_status":"established","state":{"record_version":2,"commit_count":1,"effects":[{"operation_key":"j1","result":"ok"}]},"state_origin":"fixture","event_refs":["fixture-journal:3"],"quality":{"status":"fresh"},"capabilities":[]}
  ],
  "quality":{"capture_status":"retaining","capture_pos":5,"gap_spans":[],"missing_parent_count":0},
  "laws":[{"law_id":"L4","status":"not_evaluated","method":"fixture only","scope":"j1","evidence_refs":[],"explanation":"Not a live law verdict"}],
  "metrics":[],"commands":[],"faults":[],"edge_activity":[],"evidence":[]
}
```

An actual frame uses actual normalized owner reports/probes and `observed` provenance. Fixture frame must not enable commands or claim passing law. In an actual frame missing Store evidence, its state is null/unknown; do not use fixture copy.

## Accepted record shape excerpt

```json
{
  "schema_version":"1.0.0",
  "context":{"project_id":"tax","vm_id":"fixture-vm","run_id":"fixture-run","journal_epoch":"fixture-journal","catalog_revision":"sha256:example-catalog","descriptor_revision":"sha256:example-atlas"},
  "producer_ref":{"logical_id":"lab.sink","physical_id":"lab.store","physical_instance_id":"lab.store","incarnation_id":"fixture-store1"},
  "subject_ref":{"logical_id":"lab.sink","physical_id":"lab.store","physical_instance_id":"lab.store","incarnation_id":"fixture-store1"},
  "observer_ref":{"logical_id":"lab.sink","physical_id":"lab.store","physical_instance_id":"lab.store","incarnation_id":"fixture-store1"},
  "local_seq":2,"kind":"effect_committed","job_id":"j1","attempt_id":"a1","operation_key":"j1","authority_scope":"j1","epoch":1,"message_id":"m1","correlation_id":"c1",
  "causal_parents":["fixture-journal:2"],"missing_parents":[],"outcome":"committed","fields":{"record_version":2},"post_state":{"record_version":2,"commit_count":1},"source_anchor_ids":[],"event_id":"fixture-journal:3","seq":3,"capture_pos":3,"accepted_at_ms":1700000000100,"provenance":"illustrative"
}
```

Actual event source anchor must resolve; source references in fixture planned-only. Collector stamps accepted sequence and parent resolution, never client. Full owner post-state must include bounded fields required for the subject, not just an arbitrary patch. Scope exact. No actor masquerades as another physical owner.

## Typed command request and status

```json
{
  "action":"atlas_command",
  "request":{"schema_version":"1.0.0","command_id":"c-transfer-01","expected_context":{"vm_id":"vm-example","descriptor_revision":"sha256:example-atlas","run_id":"run-example"},"target":{"logical_id":"lab.authority","physical_instance_id":"lab.store","expected_incarnation_id":"store-generation-1"},"name":"transfer_authority","args":{"job_id":"j1","worker_id":"lab.worker-b"}}
}
```

Server checks actual socket live mode and local authorization, current run/revision, target incarnation, fixed capability, args, script guard, independent target eligibility and permits. Command acceptance does not grant authority; only actual Store activation does. Return observed with activation evidence, no implicit dispatch. If stale incarnation reject with `stale_incarnation` and no state change; if accepted but status lost `unknown`, no auto-resend. Example response:

```json
{"command_id":"c-transfer-01","run_id":"run-example","name":"transfer_authority","target":"lab.authority","status":"observed","domain_outcome":"authority_activated","evidence_refs":["epoch-example:12"],"reason":null}
```

## Replay fixture sequence

| Position | Accepted illustrative record | Worker belief | Store evidence | UI |
|---:|---|---|---|---|
| 0 | baseline independent sample | idle | no result at sampled baseline | map and baseline |
| 1 | request sent (a1, epoch1, m1) | awaiting_reply | no new result observed | send only |
| 2 | Store received m1 | awaiting_reply | received, not commit | delivery arrow |
| 3 | effect committed | awaiting_reply | one actual-result-shaped fixture record | commit diamond |
| 4 | Channel suppressed matching reply | awaiting_reply | same result | X on reply only |
| 5 | timeout | unknown | prior commit, not worker knowledge | uncertainty split |
| 6 | B authority activated | A unknown | epoch2 activated | activation divider |
| 7 | B receives duplicate reused | A unknown; B done | commit count still one | reuse evidence |
| 8 | A reconciles using matching lookup | done | independent sampled result | terminal + permit release evidence when recorded |

Sequence is simplified display fixture, not a complete runtime scenario (actual permit/admit/activate/send/reply steps included in S03). At pos2 no commit shown, pos3 no suppression, pos5 no B epoch2. Add actual accepted permit/release events to complete fixture state and causal arrows; don't draw inferred links. Fixture variants: gap invalidates fields, old incarnation replaced, stale sample, missing source remote, script rejected, suspended worker and capture limit. Browser fixture smoke tests only rendering; actual W4/W5 integration must independently execute all barriers.
