#!/usr/bin/env python3
from pathlib import Path
import hashlib,json,sys
root=Path(__file__).resolve().parents[1]
cat=json.loads((root/'priv/catalog/machinery.json').read_text())
ids={c['id'] for c in cat['mechanisms']}; errors=[]
for c in cat['mechanisms']:
    nodes={n['id'] for n in c['nodes']}
    if c['initial'] not in nodes: errors.append(c['id']+' invalid initial')
    for e in c['edges']:
        if not {e['source'],e['target']} <= nodes: errors.append(c['id']+' invalid edge')
    for s in c['sources']:
        raw=(root/s['path']).read_bytes(); lines=raw.decode().splitlines()
        if hashlib.sha256(raw).hexdigest()!=s['sha256'] or '\n'.join(lines[s['start']-1:s['end']])!=s['excerpt']: errors.append(c['id']+' stale source '+s['path'])
    for s in c['scenarios']:
        for a in s['actions']:
            if (a.get('node') or a.get('preview_node')) not in nodes: errors.append(c['id']+' invalid action node')
if errors: print('\n'.join(errors)); sys.exit(1)
print(f'Catalog verified: {len(ids)} IDs, {sum(len(c["sources"]) for c in cat["mechanisms"])} source anchors, all graph and action references valid')
