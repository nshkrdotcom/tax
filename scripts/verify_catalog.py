#!/usr/bin/env python3
from pathlib import Path
import hashlib,json,sys
import jsonschema
root=Path(__file__).resolve().parents[1]
cat=json.loads((root/'priv/catalog/machinery.json').read_text())
jsonschema.validate(cat,json.loads((root/'priv/catalog/schema.json').read_text()))
ids={c['id'] for c in cat['mechanisms']}; errors=[]
assert len(ids)==len(cat['mechanisms'])
for c in cat['mechanisms']:
    nodes={n['id'] for n in c['nodes']}
    lanes=[n for lane in c['lanes'] for n in lane['nodes']]
    assert set(lanes)==nodes and len(lanes)==len(nodes), (c['id'],'lane coverage')
    assert len({lane['id'] for lane in c['lanes']})==len(c['lanes'])
    assert set(c['related'])<=ids
    if 'quorum' in c['lenses']:
        q=c['quorum']; assert q['threshold']<=len(q['members']) and len({m['id'] for m in q['members']})==len(q['members'])
    if c['initial'] not in nodes: errors.append(c['id']+' invalid initial')
    for e in c['edges']:
        if not {e['source'],e['target']} <= nodes: errors.append(c['id']+' invalid edge')
    for s in c['sources']:
        raw=(root/s['path']).read_bytes(); lines=raw.decode().splitlines()
        if hashlib.sha256(raw).hexdigest()!=s['sha256'] or '\n'.join(lines[s['start']-1:s['end']])!=s['excerpt']: errors.append(c['id']+' stale source '+s['path'])
    for s in c['scenarios']:
        for a in s['actions']:
            if (a.get('node') or a.get('preview_node')) not in nodes: errors.append(c['id']+' invalid action node')
implementation=[(str(p.relative_to(root)),hashlib.sha256(p.read_bytes()).hexdigest()) for p in sorted([*(root/'lib').rglob('*.ex'), root/'priv/catalog/rules.json', root/'mix.lock'])]
revision='sha256:'+hashlib.sha256(json.dumps([implementation,cat['mechanisms']],sort_keys=True).encode()).hexdigest()
assert revision==cat['revision'], 'stale implementation revision; regenerate catalog'
if errors: print('\n'.join(errors)); sys.exit(1)
print(f'Catalog verified: {len(ids)} IDs, {sum(len(c["sources"]) for c in cat["mechanisms"])} source anchors, all graph and action references valid')
