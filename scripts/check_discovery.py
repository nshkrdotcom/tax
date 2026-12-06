#!/usr/bin/env python3
"""Exact-range, reference, revision, invalidation and held-out fixture checks."""
import json
from pathlib import Path
import tempfile
import shutil
from discovery import ROOT, build, impact, sha


def validate(snapshot, root):
    files={f['id']:f for f in snapshot['files']}; symbols={s['id']:s for s in snapshot['symbols']}
    facts={f['id']:f for f in snapshot['facts']}
    assert len(files)==len(snapshot['files']) and len(symbols)==len(snapshot['symbols']) and len(facts)==len(snapshot['facts'])
    for f in files.values():
        raw=(root/f['path']).read_bytes(); assert sha(raw)==f['sha256']
        assert len(raw.decode().splitlines())==f['lines']
    for sy in symbols.values():
        assert sy['file_id'] in files and 1<=sy['start']<=sy['end']<=files[sy['file_id']]['lines']
        if 'parent_id' in sy: assert sy['parent_id'] in symbols
    for f in snapshot['facts']:
        file=files[f['file_id']]; raw=(root/file['path']).read_bytes(); lines=raw.decode().splitlines()
        assert file['sha256']==f['sha256']==sha(raw)
        assert f['excerpt']=='\n'.join(lines[f['start']-1:f['end']])
        assert 1<=f['start']<=f['end']<=len(lines) and f['symbol_id'] in symbols
    for c in snapshot['candidates']:
        assert c['revision']==snapshot['revision'] and c['symbol_id'] in symbols
        assert all(facts[f]['symbol_id']==c['symbol_id'] for f in c['matched'])
        assert c['status']=='candidate'


def main():
    root=ROOT/'experiments/held_out'; snapshot=build(root,'held-out-fixture');validate(snapshot,root)
    expected={tuple(x) for x in json.loads((root/'labels.json').read_text())['positives']}
    names={s['id']:s['name'] for s in snapshot['symbols']}
    predicted={(names[c['symbol_id']],c['mechanism']) for c in snapshot['candidates']}
    tp=predicted&expected; fp=predicted-expected; fn=expected-predicted
    report={'scope':'synthetic second project; not an external production benchmark',
            'true_positive':sorted(tp),'false_positive':sorted(fp),'missed':sorted(fn),
            'precision':len(tp)/len(predicted),'recall':len(tp)/len(expected),
            'candidates_to_review':len(predicted),'facts_to_review':sum(len(c['matched']) for c in snapshot['candidates']),
            'human_review_time':'not measured'}
    assert len(tp)==4 and ('Benchmark.Decoy','genserver') in fp and ('Benchmark.Dynamic','task') in fn, report
    with tempfile.TemporaryDirectory() as t:
        changed=Path(t)/'fixture';shutil.copytree(root,changed)
        p=changed/'lib/queue.ex';p.write_text(p.read_text()+'\n# edit\n')
        new=build(changed,'held-out-fixture'); result=impact(snapshot,new)
        assert result['changed']==['lib/queue.ex'] and len(result['stale_candidate_ids'])==len(snapshot['candidates'])
    current=json.loads((ROOT/'priv/catalog/discovery.json').read_text())
    rev=json.loads((ROOT/'priv/catalog/machinery.json').read_text())['revision']
    assert current==build(ROOT,'tax',rev),'stale discovery index'
    validate(current,ROOT)
    print(json.dumps(report,indent=2))
    print('Discovery checks passed: exact line evidence, candidate references and conservative invalidation')

if __name__=='__main__': main()
