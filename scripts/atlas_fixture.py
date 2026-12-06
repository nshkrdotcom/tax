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
