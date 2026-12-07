#!/usr/bin/env python3
"""Static graph integrity and direct-file browser checks (not runtime validation)."""
import hashlib
import json
import jsonschema
from pathlib import Path
from playwright.sync_api import expect, sync_playwright
from browser_checks import browser_options, launch_chromium

options = browser_options(preview=True)
ROOT=Path(__file__).resolve().parents[1]
d=json.loads((ROOT/'priv/catalog/atlas.json').read_text())
jsonschema.validate(d, json.loads((ROOT/'priv/catalog/atlas-schema.json').read_text()))
nodes={n['id']:n for n in d['nodes']};sources={s['id']:s for s in d['sources']};edges={e['id']:e for e in d['edges']}
assert len(nodes)==len(d['nodes']) and len(sources)==len(d['sources']) and len(edges)==len(d['edges'])
assert nodes['app']['parent_id'] is None
for n in nodes.values():
    cur=n;seen=set()
    while cur['parent_id']:
        assert cur['id'] not in seen;seen.add(cur['id']);cur=nodes[cur['parent_id']]
    assert cur['id']=='app'
    assert set(n['source_refs'])<=sources.keys()
    if n['runtime_kind']=='none':assert not n['physical_id'] and not n['capabilities']
for e in edges.values():
    for side in ('from','to'): assert e[side]['port'] in nodes[e[side]['node']]['ports']
    assert set(e['source_refs'])<=sources.keys()
for s in sources.values():
    p=ROOT/s['path'];raw=p.read_bytes();lines=raw.decode().splitlines()
    assert hashlib.sha256(raw).hexdigest()==s['sha256'],s['path']
    assert '\n'.join(lines[s['start']-1:s['end']])==s['excerpt'],s['id']
    for id in s['nodes']:assert s['id'] in nodes[id]['source_refs']
for r in d['coverage']:
    assert r['nodes'] and set(r['nodes'])<=nodes.keys()
    assert set(r['source_refs'])<=sources.keys()
for group in d['atomic_groups']:
    assert all(nodes[id]['physical_id']==group['physical_id'] for id in group['members'])
for cap in d['capabilities']:
    assert all(cap['id'] in nodes[t]['capabilities'] and nodes[t]['runtime_kind']!='none' for t in cap['targets'])
for assoc in d['source_associations']:
    assert assoc['anchor_id'] in sources, assoc
    subject = assoc['subject_id']
    kind = assoc['subject_kind']
    known = {'node': set(nodes), 'edge': set(edges), 'command': {c['id'] for c in d['capabilities']},
             'law': {law['id'] for law in d['laws']}, 'widget': {w['id'] for w in d['widgets']},
             'event': {f'{role}:{name}' for role, kinds in d['event_kinds'].items() for name in kinds},
             'port': {f'{n["id"]}:{port}' for n in nodes.values() for port in n['ports']},
             'guard': {g['id'] for g in d['guards']}, 'candidate': {c['id'] for c in d['discovery_candidates']}}
    assert subject in known[kind], assoc
for role, kinds in d['event_kinds'].items():
    assert role in nodes
    for name, event in kinds.items():
        assert event['source_refs'] and set(event['source_refs']) <= sources.keys(), (role, name)
ast = json.loads((ROOT/'priv/catalog/discovery.json').read_text())
assert {c['id'] for c in ast['candidates']} == {c['id'] for c in d['discovery_candidates']}
for candidate in d['discovery_candidates']:
    assert candidate['revision'] == ast['revision']
    assert set(candidate['source_refs']) <= sources.keys()
    if candidate['source_status'] != 'matching bytes':
        assert candidate['source_refs'] == []
for guard in d['guards']:
    assert guard['source_refs'] and set(guard['source_refs']) <= sources.keys()
assert {s['id'] for s in d['scenarios']} == {f'S{i:02}' for i in range(1, 10)}
assert {w['id'] for w in d['widgets']} == {f'UI{i:02}' for i in range(1, 46)}
assert len(d['fixture_frames']) == 12
for i, frame in enumerate(d['fixture_frames']):
    assert frame['mode'] == 'fixture' and frame['provenance'] == 'illustrative'
    assert frame['cursor']['pos'] == i and len(frame['events']) == i
    assert frame['instances']['lab.store']['state']['commit_count'] == (1 if i >= 7 else 0)
    assert all(e['capture_pos'] <= i for e in frame['events'])
for seq in d['fixture_sequences']:
    for i, frame in enumerate(seq['frames']):
        assert frame['mode'] == 'fixture' and frame['provenance'] == 'illustrative'
        assert frame['cursor']['pos'] == i and len(frame['events']) == i
        assert not frame['metrics'] and not frame['laws']
        accepted = set()
        for event in frame['events']:
            assert set(event['causal_parents']) <= accepted
            accepted.add(event['event_id'])
# New walkthroughs retain distinct authority records and never recover a
# volatile effect by borrowing state from the previous incarnation.
seqs = {s['id']: s['frames'] for s in d['fixture_sequences']}
capacity = seqs['capacity']
for frame in capacity:
    pool = frame['instances']['lab.pool']['state']
    assert pool['held_count'] <= pool['capacity']
    controller = frame['instances']['lab.controller']['state'] or {}
    assert controller.get('queue_count', 0) <= 8
last = capacity[-1]['instances']
assert last['lab.pool']['state']['held_count'] == 0
assert last['lab.store']['state']['commit_count'] == 2
assert set(last['lab.store']['state']['records']) == {'job', 'second'}
assert len(last['lab.controller']['state']['jobs']) == 8
assert {'queue_rejected','permit_rejected','resize_rejected'} <= {e['kind'] for e in capacity[-1]['events']}
volatile = seqs['persistence-uncertain']
assert any(f['instances']['lab.store']['state'] and f['instances']['lab.store']['state']['commit_count'] == 1 for f in volatile[:-1])
replacement = next(f for f in volatile if f['instances']['lab.store']['incarnation_id'].endswith('-replacement'))
assert replacement['instances']['lab.store']['state']['write_gate'] == 'blocked'
assert replacement['instances']['lab.store']['state']['commit_count'] == 0
assert volatile[-1]['instances']['lab.store']['state'] is None
assert volatile[-1]['instances']['lab.controller']['state']['readiness'] == 'blocked'
revision=d.pop('descriptor_revision');assert revision=='sha256:'+hashlib.sha256(json.dumps(d,sort_keys=True,ensure_ascii=False).encode()).hexdigest();d['descriptor_revision']=revision
print(f'Atlas graph integrity: {len(nodes)} nodes, {len(edges)} edges, {len(sources)} exact excerpts, {len(d["coverage"])} mappings')
with sync_playwright() as p:
    browser=launch_chromium(p, options)
    page=browser.new_page(viewport={'width':1440,'height':900},reduced_motion='reduce')
    errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
    requests=[];page.on('request',lambda r:requests.append(r.url))
    if options.content:
        print('Content fallback; file:// navigation is not verified.')
        page.set_content((ROOT/'preview/atlas.html').read_text())
    else:
        page.goto((ROOT/'preview/atlas.html').as_uri())
    expect(page.locator('h1')).to_have_text('Tax application')
    expect(page.locator('.atlas-node')).to_have_count(8)
    node=page.locator('.atlas-node[data-id="runtime"]');node.focus();node.press('Enter');expect(page.locator('#atlas-inspector')).to_contain_text('OTP runtime');expect(node).to_be_focused();node.press('Enter');expect(page.locator('h1')).to_have_text('OTP runtime')
    page.locator('.atlas-tiles a[data-nav="runtime.ledger"]').first.click();expect(page.locator('h1')).to_have_text('Shared Ledger');expect(page.locator('#atlas-controls')).to_contain_text('Read only')
    page.locator('a[data-nav="lab"]').first.click();expect(page.locator('h1')).to_have_text('Fenced-work lab');page.locator('.atlas-tiles a[data-nav="lab.controller"]').first.click();expect(page.locator('#atlas-command-form button[type=submit]')).to_be_disabled();expect(page.locator('#atlas-controls')).to_contain_text('Live lab mode required')
    page.locator('#atlas-search').fill('store_logic.ex');expect(page.locator('.atlas-search-results')).to_contain_text('store_logic.ex');page.locator('.atlas-search-results a').filter(has_text='store_logic.ex').first.click();expect(page.locator('h1')).to_have_text('Source atlas');expect(page.locator('.atlas-code')).to_be_visible();expect(page.locator('.atlas-external')).to_have_count(0);expect(page.locator('main')).to_contain_text('Reverse associations')
    page.locator('#atlas-search').fill('');page.locator('a[data-nav="coverage"]').first.click();expect(page.locator('h1')).to_have_text('coverage');expect(page.locator('tbody tr')).to_have_count(len(d['coverage']))
    # Explicit authored fixture shares the renderer and cursor, never the command transport.
    page.locator('a[data-nav="lab"]').first.click()
    page.get_by_role('button', name='Illustrative lost-reply walkthrough').click()
    expect(page.locator('.atlas-context')).to_contain_text('Illustrative authored walkthrough')
    expect(page.get_by_role('button', name='effect_committed', exact=True)).to_have_count(0)
    page.get_by_role('button', name='Play walkthrough').click()
    expect(page.locator('#atlas-position')).not_to_have_value('0')
    page.get_by_role('button', name='Pause walkthrough').click()
    page.get_by_role('button', name='Last', exact=True).click()
    expect(page.get_by_role('button', name='effect_committed', exact=True)).to_be_visible()
    page.get_by_role('button', name='effect_committed', exact=True).click()
    expect(page.locator('#atlas-inspector')).to_contain_text('Event evidence')
    page.get_by_role('button', name='Pin this observation').click()
    expect(page.get_by_role('button', name='attempt_reconciled', exact=True)).to_have_count(0)
    page.locator('.atlas-tiles a[data-nav="lab.store"]').first.click()
    expect(page.locator('#atlas-authority')).to_contain_text('commit counter 1')
    page.get_by_role('button', name='First', exact=True).click()
    expect(page.locator('#atlas-authority')).to_contain_text('commit counter 0')
    expect(page.get_by_role('button', name='effect_committed', exact=True)).to_have_count(0)
    page.locator('a[data-nav="lab.controller"]').first.click()
    expect(page.locator('#atlas-command-form [type=submit]')).to_be_disabled()
    page.locator('a[data-nav="lab"]').first.click()
    page.get_by_role('button', name='Illustrative stale authority').click()
    page.get_by_role('button', name='Last', exact=True).click()
    expect(page.get_by_role('button', name='write_rejected', exact=True)).to_be_visible()
    page.locator('#atlas-lane-filter').select_option('lab.store')
    page.locator('#atlas-event-sort').select_option('newest')
    expect(page.locator('#atlas-timeline tbody tr').first).to_contain_text('effect_committed')
    page.locator('a[data-nav="lab"]').first.click()
    page.get_by_role('button', name='Illustrative bounded capacity').click()
    page.get_by_role('button', name='Last', exact=True).click()
    page.locator('.atlas-tiles a[data-nav="lab.store"]').first.click()
    page.locator('#atlas-authority').get_by_role('button', name='second', exact=True).click()
    expect(page.locator('#atlas-inspector')).to_contain_text('Authority / effect record')
    expect(page.locator('#atlas-inspector')).to_contain_text('applied:X')
    page.locator('#atlas-inspector').get_by_role('link', name='Open job record').click()
    expect(page.locator('#atlas-inspector')).to_contain_text('Job / attempt')
    expect(page.locator('#atlas-inspector')).to_contain_text('second')
    page.locator('#atlas-jobs').get_by_role('button', name='Inspect queue guard').click()
    expect(page.locator('#atlas-inspector')).to_contain_text('queue_rejected')
    page.locator('a[data-nav="templates"]').first.click();expect(page.locator('h1')).to_have_text('Mechanism library');expect(page.locator('.atlas-tiles article')).to_have_count(14)
    page.locator('a[data-nav="app"]').first.click();expect(page.locator('h1')).to_have_text('Tax application')
    for width in (1440,1024,390):
        page.set_viewport_size({'width':width,'height':900});assert page.evaluate('document.documentElement.scrollWidth <= innerWidth+1'),width
        page.screenshot(path=f'/tmp/tax-atlas-{width}.png',full_page=True)
    assert not errors,errors
    assert all(r.startswith('file:') for r in requests),requests
    browser.close()
print('Offline atlas browser: graph selection/drill, keyboard focus, disabled controls, source/backlinks, coverage, 14 templates, responsive widths, illustrative prefix and effect inspector, no external requests.')
