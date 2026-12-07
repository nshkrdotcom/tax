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
                           fields={'illustrative': True}, post_state={'phase': base[role]['state'].get('phase')} if role.startswith('lab.worker-') else None, causal_parents=[f'{epoch}:{p}' for p in parents],
                           edge_id=edge, provenance='illustrative'))
        result.append(snapshot(pos))
    return result


def sequences():
    """Independent authored prefixes, not simulations or law evidence."""
    original = frames()

    def sequence(id, title, steps, changes=None):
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
        for pos, step in enumerate(steps, 1):
            role, kind, state, fields, parents, *edge = step
            instance = frame['instances'].setdefault(role, deepcopy(original[0]['instances'][role]))
            if instance['state'] is None:
                instance['state'] = {'run_id': run}
            instance['state'].update(deepcopy(state))
            frame['events'].append(dict(event_id=f'{epoch}:{pos}', capture_pos=pos,
                                        role=role, kind=kind, fields={'illustrative': True, **fields},
                                        post_state={'phase': instance['state'].get('phase')} if role.startswith('lab.worker-') else None,
                                        causal_parents=[f'{epoch}:{p}' for p in parents],
                                        edge_id=edge[0] if edge else None,
                                        provenance='illustrative'))
            if changes and pos in changes:
                changes[pos](frame)
            frame.update(frame_id=f'{id}:{pos}', frame_seq=pos, cursor={'pos': pos})
            result.append(deepcopy(frame))
        return dict(id=id, title=title, frames=result)

    a = {'scope': 'job', 'operation_key': 'job', 'epoch': 1, 'attempt_id': 'fixture-a',
         'owner_incarnation': 'fixture-lab.worker-a', 'payload': 'X', 'effect': None}
    b = {**a, 'epoch': 2, 'attempt_id': 'fixture-b', 'owner_incarnation': 'fixture-lab.worker-b'}
    effect = {k: b[k] for k in ('operation_key', 'payload', 'epoch', 'attempt_id', 'owner_incarnation')}
    effect['result'] = 'applied:X'
    effect_a = {**effect, 'epoch': 1, 'attempt_id': a['attempt_id'], 'owner_incarnation': a['owner_incarnation']}
    permit_a = {k: a[k] for k in ('attempt_id', 'owner_incarnation')}
    permit_b = {k: b[k] for k in ('attempt_id', 'owner_incarnation')}
    envelope_a = {'message_id': 'fixture-m-a', 'worker_id': 'a', 'request': a}
    envelope_b = {'message_id': 'fixture-m-b', 'worker_id': 'b', 'request': b}
    def grant(record, worker, previous=()):
        permit = {k: record[k] for k in ('attempt_id', 'owner_incarnation')}
        return [('lab.pool', 'permit_acquired', {'held_count': len(previous)+1, 'attempts': [*previous, permit]}, permit, [], 'lab.controller:calls:lab.pool'),
                ('lab.store', 'authority_activated', {'record_version': record['epoch'] + (1 if record.get('effect') else 0), 'records': {'job': record}}, record, [], 'lab.controller:calls:lab.authority'),
                ('lab.worker-'+worker, 'job_admitted', {'phase': 'admitted', 'grant': record}, record, [], 'lab.controller:calls:lab.worker-'+worker)]
    def request(envelope, held=False):
        w = envelope['worker_id']
        return [('lab.worker-'+w, 'request_sent', {'phase': 'running', 'message_id': envelope['message_id']}, envelope, [], 'lab.worker-'+w+':messages:lab.channel'),
                ('lab.channel', 'channel_received', {}, envelope, [], 'lab.worker-'+w+':messages:lab.channel'),
                ('lab.channel', 'message_held' if held else 'request_forwarded',
                 {'held': [envelope], 'rules': {}} if held else {'pending': [envelope], 'pending_count': 1}, envelope, [],
                 'lab.worker-'+w+':messages:lab.channel' if held else 'lab.channel:writes:lab.sink')]
    def write(envelope, record, outcome, count, version):
        return [('lab.store', 'store_received', {}, envelope, [], 'lab.channel:writes:lab.sink'),
                ('lab.store', outcome, {'records': {'job': record}, 'commit_count': count, 'record_version': version}, envelope, [], 'lab.sink:messages:lab.channel'),
                ('lab.channel', 'store_result_received', {'pending': [], 'pending_count': 0}, envelope, [], 'lab.sink:messages:lab.channel')]
    def reply(envelope, outcome, result, held):
        w = envelope['worker_id']
        return [('lab.channel', 'reply_forwarded', {}, envelope, [], 'lab.channel:messages:lab.worker-'+w),
                ('lab.worker-'+w, 'reply_observed', {'phase': outcome, 'result': result}, envelope, [], 'lab.channel:messages:lab.worker-'+w),
                ('lab.pool', 'permit_released', {'held_count': len(held), 'attempts': held}, envelope, [], 'lab.worker-'+w+':calls:lab.pool')]
    def status(role, runtime, state=None, reason=None):
        def update(frame):
            instance = frame['instances'][role]
            instance['runtime_status'] = runtime
            if state is not None:
                instance['state'] = {'run_id': frame['context']['run_id'], **deepcopy(state)}
                instance['quality'] = {'status': 'illustrative'}
            if reason:
                instance['quality'] = {'status': 'unavailable', 'reason': reason}
                instance['state'] = None
        return update
    def replace_owner(role, state):
        def update(frame):
            instance = frame['instances'][role]
            old = instance['incarnation_id']
            pos = len(frame['events'])
            instance.update(incarnation_id=old+'-replacement', state={'run_id': frame['context']['run_id'], **state}, runtime_status='unknown', quality={'status': 'illustrative'})
            frame.setdefault('lifecycle', []).append({'role': role, 'incarnation_id': old, 'position': pos,
                'status': 'superseded in illustrative reports', 'event_id': frame['events'][-1]['event_id']})
            frame.setdefault('incarnation_positions', []).append({'role': role, 'incarnation_id': old, 'position': pos-1})
        return update
    def capacity_walkthrough():
        # S06: separate jobs and authorities, bounded queue, two held permits.
        second = {**b, 'scope': 'second', 'operation_key': 'second', 'epoch': 1}
        second_effect = {**effect, 'operation_key': 'second', 'epoch': 1}
        second_envelope = {**envelope_b, 'request': second}
        jobs = {}
        steps = []
        def add(role, kind, state, fields, parents=(), edge=None):
            steps.append((role, kind, deepcopy(state), deepcopy(fields), list(parents), edge))
            return len(steps)
        def job_state(job, status, worker=None, attempt=None):
            jobs[job] = {'job_id': job, 'payload': 'synthetic' if job.startswith('surge-') else 'X', 'status': status,
                         'worker_id': worker, 'attempt_id': attempt}
            return {'readiness': 'ready', 'jobs': deepcopy(jobs),
                    'queue_count': sum(j['status'] == 'queued' for j in jobs.values())}
        pool_edge = 'lab.controller:calls:lab.pool'
        add('lab.pool', 'capacity_changed', {'capacity': 1}, {'value': 1}, edge=pool_edge)
        for job in ['job', 'second'] + [f'surge-{i}' for i in range(1, 7)]:
            add('lab.controller', 'job_queued', job_state(job, 'queued'), {'job_id': job})
        add('lab.controller', 'queue_rejected', {'queue_count': 8},
            {'name': 'submit_job', 'job_id': 'overflow', 'reason': 'queue_full', 'guard_id': 'queue-capacity', 'queued_count': 8}, [len(steps)])
        add('lab.channel', 'rule_installed', {'rules': {'hold': 'a'}}, {'worker_id': 'a'},
            edge='lab.controller:calls:lab.channel')
        for step in grant(a, 'a'):
            steps.append(step)
        add('lab.controller', 'job_admitted', job_state('job', 'admitted', 'a', a['attempt_id']), {'job_id': 'job'})
        steps.extend(request(envelope_a, held=True))
        held = len(steps)
        add('lab.pool', 'permit_rejected', {}, {**permit_b, 'reason': 'capacity', 'guard_id': 'pool-capacity'}, [held], pool_edge)
        add('lab.pool', 'capacity_changed', {'capacity': 2}, {'value': 2}, edge=pool_edge)
        add('lab.pool', 'permit_acquired', {'held_count': 2, 'attempts': [permit_a, permit_b]}, permit_b, [len(steps)], pool_edge)
        add('lab.store', 'authority_activated', {'record_version': 2, 'records': {'job': a, 'second': second}}, second,
            [len(steps)], 'lab.controller:calls:lab.authority')
        add('lab.worker-b', 'job_admitted', {'phase': 'admitted', 'grant': second}, second,
            [len(steps)], 'lab.controller:calls:lab.worker-b')
        add('lab.controller', 'job_admitted', job_state('second', 'admitted', 'b', b['attempt_id']), {'job_id': 'second'})
        add('lab.pool', 'resize_rejected', {}, {'value': 1, 'reason': 'held_exceeds_capacity', 'guard_id': 'pool-capacity'}, [len(steps)], pool_edge)
        steps.extend(request(second_envelope))
        add('lab.store', 'store_received', {}, second_envelope, [len(steps)], 'lab.channel:writes:lab.sink')
        records = {'job': a, 'second': {**second, 'effect': second_effect}}
        add('lab.store', 'effect_committed', {'records': records, 'commit_count': 1, 'record_version': 3}, second_envelope, [len(steps)], 'lab.sink:messages:lab.channel')
        add('lab.channel', 'store_result_received', {'pending': [], 'pending_count': 0}, second_envelope, [len(steps)], 'lab.sink:messages:lab.channel')
        steps.extend(reply(second_envelope, 'done', second_effect, [permit_a]))
        add('lab.controller', 'job_terminal_reported', job_state('second', 'done', 'b', b['attempt_id']), {'job_id': 'second'}, [len(steps)], 'lab.worker-b:messages:lab.controller')
        add('lab.channel', 'message_released', {'held': [], 'pending': [envelope_a], 'pending_count': 1}, envelope_a, [held], 'lab.worker-a:messages:lab.channel')
        add('lab.store', 'store_received', {}, envelope_a, [len(steps)], 'lab.channel:writes:lab.sink')
        add('lab.store', 'effect_committed', {'records': {**records, 'job': {**a, 'effect': effect_a}}, 'commit_count': 2, 'record_version': 4}, envelope_a, [len(steps)], 'lab.sink:messages:lab.channel')
        add('lab.channel', 'store_result_received', {'pending': [], 'pending_count': 0}, envelope_a, [len(steps)], 'lab.sink:messages:lab.channel')
        steps.extend(reply(envelope_a, 'done', effect_a, []))
        add('lab.controller', 'job_terminal_reported', job_state('job', 'done', 'a', a['attempt_id']), {'job_id': 'job'}, [len(steps)], 'lab.worker-a:messages:lab.controller')
        return sequence('capacity', 'Illustrative bounded capacity', steps)

    def volatile_walkthrough():
        # Contrast S07: the old acknowledged effect is historical, not recovered.
        committed = {**a, 'effect': effect_a}
        steps = grant(a, 'a') + request(envelope_a) + write(envelope_a, committed, 'effect_committed', 1, 2) + reply(envelope_a, 'done', effect_a, [])
        steps += [('lab.store', 'snapshot', {'write_gate': 'blocked'}, {'open': False}, []),
                  ('lab.channel', 'snapshot', {'blocked': True}, {}, []),
                  ('lab.controller', 'store_restart_expected', {'readiness': 'ready'}, {'incarnation_id': a['owner_incarnation'].replace('worker-a', 'store'), 'record_version': 2}, [], 'lab.controller:calls:lab.sink')]
        expected = len(steps)
        empty = {'profile': 'volatile', 'records': {}, 'record_version': 0, 'commit_count': 0, 'write_gate': 'blocked'}
        before = {'records': {'job': committed}, 'record_version': 2, 'commit_count': 1}
        after = {k: empty[k] for k in ('records', 'record_version', 'commit_count')}
        steps += [('lab.store', 'snapshot', {}, {'profile': 'volatile'}, [expected]),
                  ('lab.controller', 'store_replacement_blocked', {}, {'previous_incarnation': 'fixture-lab.store', 'incarnation_id': 'fixture-lab.store-replacement', 'profile': 'volatile', 'before': before, 'after': after, 'write_gate': 'blocked', 'channel_blocked': True}, [expected+1], 'lab.controller:calls:lab.sink'),
                  ('lab.controller', 'run_blocked', {'readiness': 'blocked'}, {'reason': 'Reset required; prior effect not recovered'}, [expected+2])]
        def torn_down(frame):
            for role in ('lab.store', 'lab.pool', 'lab.channel', 'lab.worker-a', 'lab.worker-b'):
                status(role, 'down', reason='Illustrative blocked run teardown')(frame)
        return sequence('persistence-uncertain', 'Illustrative replacement uncertainty', steps,
                        {expected: status('lab.store', 'unknown', reason='Illustrative owner unavailable during replacement'),
                         expected+1: replace_owner('lab.store', empty), expected+3: torn_down})

    result = [
        sequence('stale-authority', 'Illustrative stale authority',
            grant(a, 'a') + [('lab.channel', 'rule_installed', {'rules': {'hold': 'a'}}, {}, [])] +
            request(envelope_a, held=True) + [('lab.controller', 'worker_suspended', {}, {'target': 'lab.worker-a'}, [])] +
            grant(b, 'b', [permit_a]) +
            [('lab.channel', 'message_released', {'held': [], 'pending': [envelope_a], 'pending_count': 1}, envelope_a, [], 'lab.worker-a:messages:lab.channel')] +
            write(envelope_a, b, 'write_rejected', 0, 2) +
            [('lab.channel', 'reply_forwarded', {}, {**envelope_a, 'outcome': 'stale_authority'}, [], 'lab.channel:messages:lab.worker-a')] +
            request(envelope_b) + write(envelope_b, {**b, 'effect': effect}, 'effect_committed', 1, 3) +
            reply(envelope_b, 'done', effect, [permit_a]) +
            [('lab.controller', 'worker_resumed', {}, {'target': 'lab.worker-a'}, [])] +
            reply(envelope_a, 'rejected', 'stale_authority', [])[1:],
            {8: status('lab.worker-a', 'suspended', reason='Illustrative paused worker'),
             26: status('lab.worker-a', 'unknown', {'phase': 'running', 'grant': a, 'message_id': envelope_a['message_id']})}),
        capacity_walkthrough(),
        volatile_walkthrough(),
    ]

    committed_a = {**a, 'effect': effect_a}
    committed_b = {**b, 'effect': effect_a}
    result.extend([
        sequence('clean-job', 'Illustrative clean job',
            [('lab.controller', 'job_queued', {'jobs': {'job': {'job_id': 'job', 'payload': 'X', 'status': 'queued'}}}, {}, [])] +
            grant(a, 'a') + request(envelope_a) + write(envelope_a, committed_a, 'effect_committed', 1, 2) +
            reply(envelope_a, 'done', effect_a, []) +
            [('lab.controller', 'job_terminal_reported', {'jobs': {'job': {'job_id': 'job', 'status': 'done', 'attempt_id': a['attempt_id'], 'worker_id': 'a', 'payload': 'X'}}}, {}, [])]),
        sequence('duplicate-reuse', 'Illustrative lost reply, reuse and reconciliation',
            grant(a, 'a') + [('lab.channel', 'rule_installed', {'rules': {'drop': 'a'}}, {}, [])] +
            request(envelope_a) + write(envelope_a, committed_a, 'effect_committed', 1, 2) +
            [('lab.channel', 'message_dropped', {'rules': {}}, envelope_a, [], 'lab.channel:messages:lab.worker-a'),
             ('lab.worker-a', 'attempt_timeout', {'phase': 'unknown'}, envelope_a, [])] +
            grant(committed_b, 'b', [permit_a]) + request(envelope_b) +
            write(envelope_b, committed_b, 'duplicate_reused', 1, 3) + reply(envelope_b, 'done', effect_a, [permit_a]) +
            [('lab.store', 'effect_lookup', {}, {'scope': 'job', 'effect': effect_a}, [], 'lab.worker-a:reads:lab.store'),
             ('lab.worker-a', 'attempt_reconciled', {'phase': 'done', 'result': effect_a}, envelope_a, [], 'lab.worker-a:reads:lab.store'),
             ('lab.pool', 'permit_released', {'held_count': 0, 'attempts': []}, permit_a, [], 'lab.worker-a:calls:lab.pool')]),
        sequence('conflicting-requests', 'Illustrative conflict rejection',
            grant(a, 'a') + request(envelope_a) + write(envelope_a, committed_a, 'effect_committed', 1, 2) +
            reply(envelope_a, 'done', effect_a, []) +
            [('lab.store', 'write_rejected', {}, {'request': {**a, 'payload': 'Y'}, 'reason': 'payload_conflict'}, []),
             ('lab.store', 'write_rejected', {}, {'request': {**a, 'epoch': 2}, 'reason': 'stale_authority'}, []),
             ('lab.store', 'write_rejected', {}, {'request': {**a, 'attempt_id': 'wrong'}, 'reason': 'stale_authority'}, [])]),
        sequence('synced-replacement', 'Illustrative synced-file replacement',
            [('lab.store', 'snapshot', {'profile': 'synced-file'}, {}, [])] + grant(a, 'a') + request(envelope_a) +
            write(envelope_a, committed_a, 'effect_committed', 1, 2) + reply(envelope_a, 'done', effect_a, []) +
            [('lab.controller', 'store_restart_expected', {}, {'quiescent': True}, []),
             ('lab.controller', 'store_reopened', {}, {'same_record_version': 2}, []),
             ('lab.store', 'effect_lookup', {}, {'scope': 'job', 'effect': effect_a}, [])],
            {14: status('lab.store', 'unknown', reason='Illustrative owner unavailable during replacement'),
             15: replace_owner('lab.store', {'profile': 'synced-file', 'records': {'job': committed_a}, 'record_version': 2, 'commit_count': 1, 'write_gate': 'open'})}),
    ])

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

    def reconnect_example(f):
        f['instances'] = deepcopy(frames()[0]['instances'])
        for instance in f['instances'].values():
            if instance['state'] is not None:
                instance['state']['run_id'] = f['context']['run_id']
        f['quality']['status'] = 'Illustrative resnapshot after reconnect; no command resend'

    def reset_example(f):
        # The walkthrough's own epoch is stable; the depicted old run is discarded.
        for role, instance in frames()[0]['instances'].items():
            replace_owner(role, instance['state'] or {})(f)
            current = f['instances'][role]
            if current['state']:
                current['state']['run_id'] = f['context']['run_id']
        f['quality']['status'] = 'Illustrative new run baseline; old command context unavailable'

    def alias(f):
        f['quality']['status'] = 'Illustrative Store / Authority / Sink alias: one physical owner'

    case('stale-sample', 'Illustrative stale sample', 'lab.pool', 'snapshot', {}, {}, stale)
    case('producer-gap', 'Illustrative missing evidence', 'lab.channel', 'outcome_unknown', {}, {}, gap)
    result.append(sequence('reset-boundary', 'Illustrative reset and replacement',
        grant(a, 'a') + request(envelope_a, held=True) +
        [('lab.controller', 'worker_suspended', {}, {'target': 'lab.worker-a'}, []),
         ('lab.controller', 'run_ready', {'jobs': {}, 'commands': []}, {'reset': True}, []),
         ('lab.controller', 'command_intent_rejected', {}, {'reason': 'stale_context', 'old_run': True}, [])],
        {7: status('lab.worker-a', 'suspended', reason='Illustrative paused worker'),
         8: reset_example}))
    case('store-alias', 'Illustrative one physical Store owner', 'lab.store', 'authority_activated',
         {'record_version': 1, 'records': {'job': a}}, {}, alias)
    result.append(sequence('rejected-command', 'Illustrative rejected capacity change',
        [('lab.pool', 'permit_acquired', {'held_count': 2, 'attempts': [permit_a, permit_b]}, {}, []),
         ('lab.controller', 'command_requested', {'commands': [{'command_id': 'fixture-command', 'name': 'set_capacity', 'status': 'requested'}]}, {'value': 1}, []),
         ('lab.pool', 'resize_rejected', {}, {'value': 1, 'held_count': 2}, []),
         ('lab.controller', 'command_rejected', {'commands': [{'command_id': 'fixture-command', 'name': 'set_capacity', 'status': 'rejected', 'detail': 'Illustrative below held capacity', 'evidence_refs': []}]}, {}, []),
         ('lab.pool', 'permit_released', {'held_count': 1, 'attempts': [permit_b]}, {}, []),
         ('lab.pool', 'capacity_changed', {'capacity': 1}, {'value': 1}, [])]))
    result.append(sequence('suspended-worker', 'Illustrative suspended worker',
        grant(a, 'a') + request(envelope_a) +
        [('lab.controller', 'worker_suspended', {}, {'target': 'lab.worker-a'}, []),
         ('lab.worker-a', 'snapshot', {}, {'probe_unavailable': True}, []),
         ('lab.controller', 'worker_resumed', {}, {'target': 'lab.worker-a'}, []),
         ('lab.controller', 'worker_down', {}, {'target': 'lab.worker-a'}, []),
         ('lab.pool', 'permit_released', {'held_count': 0, 'attempts': []}, {'reason': 'owner_down'}, []),
         ('lab.worker-a', 'worker_restarted', {}, {}, [])],
        {7: suspended, 8: suspended, 9: status('lab.worker-a', 'unknown', {'phase': 'running', 'grant': a}),
         10: status('lab.worker-a', 'down', reason='Illustrative DOWN report'),
         12: replace_owner('lab.worker-a', {'phase': 'idle', 'grant': None, 'result': None})}))
    result.append(sequence('unavailable-probe', 'Illustrative unavailable probe',
        [('lab.worker-b', 'snapshot', {}, {'probe': 'unavailable'}, []),
         ('lab.worker-b', 'snapshot', {'phase': 'idle'}, {'probe': 'returned'}, [])],
        {1: unavailable, 2: status('lab.worker-b', 'unknown', {'phase': 'idle', 'grant': None})}))
    case('invalid-source', 'Illustrative invalid source link', 'lab.controller', 'command_requested', {}, {}, invalid_source)
    result.append(sequence('disconnect', 'Illustrative disconnected observation',
        [('lab.controller', 'snapshot', {}, {'transport': 'disconnected'}, []),
         ('lab.controller', 'snapshot', {}, {'transport': 'reconnected', 'resend': False}, [])],
        {1: disconnected, 2: reconnect_example}))
    return result
