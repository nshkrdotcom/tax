"""Authored illustrative lost-reply walkthrough; never runtime evidence."""
from copy import deepcopy


def frames():
    run, epoch = 'fixture-run', 'fixture-epoch'
    roles = ['lab.controller', 'lab.pool', 'lab.store', 'lab.channel', 'lab.worker-a', 'lab.worker-b']
    base = {r: {'physical_id': r, 'physical_instance_id': r, 'incarnation_id': 'fixture-' + r,
                'runtime_status': 'unknown', 'state_origin': 'fixture', 'quality': {'status': 'illustrative'},
                'state': None, 'metrics': {}} for r in roles}
    record = {'scope': 'job', 'operation_key': 'job', 'epoch': 1, 'attempt_id': 'fixture-a1',
              'owner_incarnation': 'fixture-lab.worker-a', 'payload': 'X', 'effect': None}
    effect = {'operation_key': 'job', 'payload': 'X', 'result': 'applied:X', 'epoch': 1,
              'attempt_id': 'fixture-a1', 'owner_incarnation': 'fixture-lab.worker-a'}
    committed = {**record, 'effect': effect}
    base['lab.pool']['state'] = {'run_id': run, 'capacity': 2, 'held_count': 0, 'attempts': []}
    base['lab.store']['state'] = {'run_id': run, 'profile': 'volatile', 'record_version': 0, 'commit_count': 0, 'records': {}, 'write_gate': 'open'}
    base['lab.channel']['state'] = {'run_id': run, 'pending': [], 'pending_count': 0, 'held': [], 'rules': {}}
    for worker in ('a', 'b'):
        base['lab.worker-'+worker]['state'] = {'run_id': run, 'phase': 'idle', 'grant': None, 'result': None}
    events, result = [], []
    steps = [
        ('lab.pool', 'permit_acquired', {'held_count': 1, 'attempts': [{'attempt_id': 'fixture-a1', 'owner_incarnation': record['owner_incarnation']}]}, [], None),
        ('lab.store', 'authority_activated', {'record_version': 1, 'records': {'job': record}}, [1], None),
        ('lab.worker-a', 'job_admitted', {'phase': 'admitted', 'grant': record}, [2], None),
        ('lab.worker-a', 'request_sent', {'phase': 'running', 'message_id': 'fixture-m1'}, [3], 'lab.worker-a:messages:lab.channel'),
        ('lab.channel', 'channel_received', {'pending_count': 1}, [4], 'lab.worker-a:messages:lab.channel'),
        ('lab.store', 'store_received', {}, [5], 'lab.channel:writes:lab.sink'),
        ('lab.store', 'effect_committed', {'record_version': 2, 'commit_count': 1, 'records': {'job': committed}}, [6], 'lab.sink:messages:lab.channel'),
        ('lab.channel', 'message_dropped', {'pending_count': 0, 'pending': []}, [7], 'lab.channel:messages:lab.worker-a'),
        ('lab.worker-a', 'attempt_timeout', {'phase': 'unknown'}, [], None),
        ('lab.worker-a', 'attempt_reconciled', {'phase': 'done', 'result': effect}, [7], None),
        ('lab.pool', 'permit_released', {'held_count': 0, 'attempts': []}, [10], None),
    ]
    def snapshot(pos):
        return dict(mode='fixture', provenance='illustrative', consistent_cut=False,
                    context={'run_id': run, 'journal_epoch': epoch}, frame_id=f'fixture:{pos}', frame_seq=pos,
                    cursor={'pos': pos}, capture={'run_id': run, 'epoch': epoch, 'head': len(steps), 'status': 'illustrative'},
                    instances=deepcopy(base), events=deepcopy(events), metrics=[], laws=[], quality={'status': 'Illustrative authored walkthrough; not observed and no commands enabled.'})
    result.append(snapshot(0))
    for pos, (role, kind, changes, parents, edge) in enumerate(steps, 1):
        base[role]['state'].update(deepcopy(changes))
        events.append(dict(event_id=f'{epoch}:{pos}', capture_pos=pos, role=role, kind=kind,
                           fields={'illustrative': True}, causal_parents=[f'{epoch}:{p}' for p in parents],
                           edge_id=edge, provenance='illustrative'))
        result.append(snapshot(pos))
    return result


def sequences():
    """Independent authored prefixes, not simulations or law evidence."""
    original = frames()

    def sequence(id, title, steps):
        frame = deepcopy(original[0])
        epoch = 'fixture-' + id + '-epoch'
        run = 'fixture-' + id + '-run'
        frame['context'] = {'run_id': run, 'journal_epoch': epoch}
        frame['capture'].update(run_id=run, epoch=epoch, head=len(steps))
        frame['frame_id'] = id + ':0'
        for instance in frame['instances'].values():
            if instance['state'] is not None:
                instance['state']['run_id'] = run
        result = [deepcopy(frame)]
        for pos, (role, kind, state, fields, parents) in enumerate(steps, 1):
            instance = frame['instances'][role]
            if instance['state'] is None:
                instance['state'] = {'run_id': run}
            instance['state'].update(deepcopy(state))
            frame['events'].append(dict(event_id=f'{epoch}:{pos}', capture_pos=pos,
                                        role=role, kind=kind, fields={'illustrative': True, **fields},
                                        causal_parents=[f'{epoch}:{p}' for p in parents],
                                        provenance='illustrative'))
            frame.update(frame_id=f'{id}:{pos}', frame_seq=pos, cursor={'pos': pos})
            result.append(deepcopy(frame))
        return dict(id=id, title=title, frames=result)

    a = {'scope': 'job', 'operation_key': 'job', 'epoch': 1, 'attempt_id': 'fixture-a',
         'owner_incarnation': 'fixture-lab.worker-a', 'payload': 'X', 'effect': None}
    b = {**a, 'epoch': 2, 'attempt_id': 'fixture-b', 'owner_incarnation': 'fixture-lab.worker-b'}
    effect = {**b, 'result': 'applied:X'}
    result = [
        sequence('stale-authority', 'Illustrative stale authority', [
            ('lab.store', 'authority_activated', {'record_version': 1, 'records': {'job': a}}, {}, []),
            ('lab.store', 'authority_activated', {'record_version': 2, 'records': {'job': b}}, {}, [1]),
            ('lab.store', 'write_rejected', {}, {'request': a, 'reason': 'stale_authority'}, [2]),
            ('lab.store', 'effect_committed', {'record_version': 3, 'commit_count': 1,
                                               'records': {'job': {**b, 'effect': effect}}}, {'request': b}, [2]),
        ]),
        sequence('capacity', 'Illustrative bounded capacity', [
            ('lab.pool', 'capacity_changed', {'capacity': 1}, {'value': 1}, []),
            ('lab.pool', 'permit_acquired', {'held_count': 1, 'attempts': [a]}, {}, [1]),
            ('lab.controller', 'job_queued', {'queue_count': 1}, {'reason': 'capacity'}, [2]),
            ('lab.pool', 'permit_released', {'held_count': 0, 'attempts': []}, {}, [2]),
            ('lab.pool', 'permit_acquired', {'held_count': 1, 'attempts': [b]}, {}, [3, 4]),
        ]),
        sequence('persistence-uncertain', 'Illustrative replacement uncertainty', [
            ('lab.store', 'authority_activated', {'profile': 'volatile', 'record_version': 1,
                                                  'records': {'job': a}}, {}, []),
            ('lab.controller', 'store_restart_expected', {'status': 'replacing'}, {}, [1]),
            ('lab.controller', 'store_replacement_blocked', {'status': 'blocked'},
             {'reason': 'No supported recovery evidence'}, [2]),
        ]),
    ]

    # Deliberately authored unavailable states; no live process, timestamps,
    # source verification or law results are invented by these examples.
    def case(id, title, role, kind, state, fields, change):
        row = sequence(id, title, [(role, kind, state, fields, [])])
        change(row['frames'][-1])
        result.append(row)

    def stale(f):
        f['instances']['lab.pool']['quality'] = {'status': 'stale', 'reason': 'Illustrative aged observation'}
        f['quality']['status'] = 'Illustrative stale sample: do not treat as current'

    def gap(f):
        f['events'][-1].update(producer_gap={'from': 2, 'to': 4}, missing_parents=['illustrative-missing-parent'])
        f['capture'].update(gap_count=1, missing_parent_count=1, collector_loss=True, first_loss_after_pos=0,
                            losses=[{'after_pos': 0, 'reason': 'illustrative producer loss', 'local_seq': 2}])

    def replacement(f):
        old = f['instances']['lab.worker-a']['incarnation_id']
        f['instances']['lab.worker-a'].update(incarnation_id=old + '-replacement', state=None)
        f['lifecycle'] = [{'role': 'lab.worker-a', 'incarnation_id': old, 'position': 1,
                          'status': 'superseded in illustrative reports', 'event_id': f['events'][-1]['event_id']}]
        f['quality']['status'] = 'Illustrative reset boundary; earlier owner cannot be selected as current'

    def suspended(f):
        f['instances']['lab.worker-a'].update(runtime_status='suspended', state=None,
            quality={'status': 'unavailable', 'reason': 'Illustrative suspended probe'})

    def unavailable(f):
        f['instances']['lab.worker-b'].update(runtime_status='unknown', state=None, metrics={},
            quality={'status': 'unavailable', 'reason': 'Illustrative missing owner probe'})

    def invalid_source(f):
        f['quality']['status'] = 'Illustrative invalid source mapping; no exact link inferred'
        f['events'][-1]['source_anchor_ids'] = ['fixture-unmapped-anchor']

    def disconnected(f):
        f['quality']['status'] = 'Illustrative disconnect: no fresh data and no command retry'
        f['instances'] = {}

    def alias(f):
        f['quality']['status'] = 'Illustrative Store / Authority / Sink alias: one physical owner'

    case('stale-sample', 'Illustrative stale sample', 'lab.pool', 'snapshot', {}, {}, stale)
    case('producer-gap', 'Illustrative missing evidence', 'lab.channel', 'outcome_unknown', {}, {}, gap)
    case('reset-boundary', 'Illustrative reset and replacement', 'lab.controller', 'run_ready', {}, {}, replacement)
    case('store-alias', 'Illustrative one physical Store owner', 'lab.store', 'authority_activated',
         {'record_version': 1, 'records': {'job': a}}, {}, alias)
    case('rejected-command', 'Illustrative rejected capacity change', 'lab.controller', 'command_rejected',
         {'commands': [{'command_id': 'fixture-command', 'name': 'set_capacity', 'status': 'rejected',
                        'detail': 'Illustrative below held capacity', 'evidence_refs': []}]}, {}, lambda f: None)
    case('suspended-worker', 'Illustrative suspended worker', 'lab.worker-a', 'snapshot', {}, {}, suspended)
    case('unavailable-probe', 'Illustrative unavailable probe', 'lab.worker-b', 'snapshot', {}, {}, unavailable)
    case('invalid-source', 'Illustrative invalid source link', 'lab.controller', 'command_requested', {}, {}, invalid_source)
    case('disconnect', 'Illustrative disconnected observation', 'lab.controller', 'snapshot', {}, {}, disconnected)
    return result
