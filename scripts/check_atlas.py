#!/usr/bin/env python3
"""Static graph integrity and direct-file browser checks (not runtime validation)."""
import hashlib
import json
import os
from pathlib import Path
from playwright.sync_api import expect, sync_playwright
ROOT=Path(__file__).resolve().parents[1]
d=json.loads((ROOT/'priv/catalog/atlas.json').read_text())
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
revision=d.pop('descriptor_revision');assert revision=='sha256:'+hashlib.sha256(json.dumps(d,sort_keys=True,ensure_ascii=False).encode()).hexdigest();d['descriptor_revision']=revision
print(f'Atlas graph integrity: {len(nodes)} nodes, {len(edges)} edges, {len(sources)} exact excerpts, {len(d["coverage"])} mappings')
with sync_playwright() as p:
    browser=p.chromium.launch(executable_path=os.environ.get('TAX_CHROMIUM','/usr/bin/chromium'))
    page=browser.new_page(viewport={'width':1440,'height':900},reduced_motion='reduce')
    errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
    requests=[];page.on('request',lambda r:requests.append(r.url))
    if os.environ.get('TAX_PREVIEW_CONTENT') == '1':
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
    page.locator('a[data-nav="templates"]').first.click();expect(page.locator('h1')).to_have_text('Mechanism library');expect(page.locator('.atlas-tiles article')).to_have_count(14)
    page.locator('a[data-nav="app"]').first.click();expect(page.locator('h1')).to_have_text('Tax application')
    for width in (1440,1024,390):
        page.set_viewport_size({'width':width,'height':900});assert page.evaluate('document.documentElement.scrollWidth <= innerWidth+1'),width
        page.screenshot(path=f'/tmp/tax-atlas-{width}.png',full_page=True)
    assert not errors,errors
    assert all(r.startswith('file:') for r in requests),requests
    browser.close()
print('Offline atlas browser: graph selection/drill, keyboard focus, disabled controls, source/backlinks, coverage, 14 templates, responsive widths, no external requests.')
