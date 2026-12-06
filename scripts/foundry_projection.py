#!/usr/bin/env python3
"""Experimental declared-model adapter seam. No Foundry service or executable input."""
import json
from pathlib import Path
from formal_probe import actions
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'experiments/foundry'

def unique(rows):
    ids=[x['id'] for x in rows]
    if len(ids)!=len(set(ids)) or not all(isinstance(i,str) and 0<len(i)<=64 for i in ids):
        raise ValueError('Invalid or repeated stable identity')
    return set(ids)

def project(model):
    if model['schema_version']!='0.1.0': raise ValueError('Unsupported experiment schema')
    roles=unique(model['roles']); templates=unique(model['templates']); instances=unique(model['instances'])
    groups=unique(model['atomic_groups']); unique(model['relations'])
    bindings=set()
    for i in model['instances']:
        if i['template'] not in templates or i['role'] not in roles: raise ValueError('Unbound instance')
    for b in model['bindings']:
        key=(b['role'],b['instance'])
        if b['role'] not in roles or b['instance'] not in instances or key in bindings: raise ValueError('Invalid binding')
        if not any(i['id']==b['instance'] and i['role']==b['role'] for i in model['instances']):raise ValueError('Role mismatch')
        bindings.add(key)
    if bindings!={(i['role'],i['id']) for i in model['instances']}:raise ValueError('Missing binding')
    for g in model['atomic_groups']:
        if not g['instances'] or not set(g['instances'])<=instances:raise ValueError('Unknown atomic participant')
    for edge in model['relations']:
        if edge['source'] not in instances or edge['target'] not in instances or edge['atomic_group'] not in groups:raise ValueError('Dangling relation')
    # Keep original declarations, never claim they describe implementation.
    return dict(schema_version='0.1.0',provenance='declared',authority='external canonical input; Tax projection only',
                model_id=model['id'],revision=model['revision'],roles=model['roles'],templates=model['templates'],bindings=model['bindings'],
                nodes=model['instances'],edges=model['relations'],atomic_groups=model['atomic_groups'],
                lenses=['graph','sequence'],lanes=[dict(id=r['id'],title=r['id'],nodes=[i['id'] for i in model['instances'] if i['role']==r['id']]) for r in model['roles']],
                evidence='missing: no source or runtime binding verification',obligations=['Validate upstream schema and semantics before real integration'])

def main():
    import copy,hashlib
    model=dict(schema_version='0.1.0',id='permit-delivery',templates=[{'id':'admission'},{'id':'delivery'}],roles=[{'id':'permit'},{'id':'client'}],
               instances=[{'id':'pool','template':'admission','role':'permit'}]+[{'id':f'client-{k}','template':'delivery','role':'client'} for k in 'ab'],
               bindings=[{'role':'permit','instance':'pool'}]+[{'role':'client','instance':f'client-{k}'} for k in 'ab'],
               atomic_groups=[dict(id=n,instances=['pool',f'client-{n.split("_")[1]}'],guards=g,writes=w) for n,g,w in actions()],
               relations=[dict(id=n,source=f'client-{n.split("_")[1]}',target='pool',atomic_group=n) for n,_,_ in actions()])
    model['revision']='sha256:'+hashlib.sha256(json.dumps(model,sort_keys=True).encode()).hexdigest()
    result=project(model);assert result['atomic_groups']==model['atomic_groups'] and result['nodes']==model['instances']
    bad=copy.deepcopy(model);bad['relations'][0]['target']='missing'
    try:project(bad)
    except ValueError:pass
    else:raise AssertionError('Dangling relation accepted')
    OUT.mkdir(parents=True,exist_ok=True)
    for name,doc in [('canonical_fixture',model),('projection',result)]:
        (OUT/(name+'.json')).write_text(json.dumps(doc,indent=2)+'\n')
    print('Foundry projection experiment passed: identity, bindings, atomic groups, dangling relation rejection')
if __name__=='__main__':main()
