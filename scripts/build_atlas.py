#!/usr/bin/env python3
"""Generate the curated atlas. No execution, remote IO, or inferred runtime roles."""
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'priv/catalog/atlas.json'
CAT = json.loads((ROOT / 'priv/catalog/machinery.json').read_text())
N, E, S, P, C = [], [], [], [], []


def node(id, title, summary, parent='app', kind='role', physical=None, runtime='none', files=(), templates=()):
    N.append(dict(id=id, title=title, summary=summary, parent_id=parent,
                  subsystem_id=id if parent == 'app' else (parent if parent else 'app'),
                  kind=kind, physical_id=physical, runtime_kind=runtime, files=list(files),
                  source_refs=[], template_refs=list(templates), ports=['in', 'out'],
                  capabilities=[], detail_widgets=['identity', 'state', 'source', 'neighbors'],
                  coverage='declared' if runtime == 'none' else 'sampled'))


def role(id, title, summary, parent, file, physical=None, runtime='process', templates=()):
    node(id, title, summary, parent, physical=physical or id, runtime=runtime,
         files=[file] if file else [], templates=templates)


def edge(a, b, kind, label, suffix=''):
    E.append(dict(id=f'{a}:{kind}:{b}{suffix}', **{'from': {'node': a, 'port': 'out'}, 'to': {'node': b, 'port': 'in'}},
                  kind=kind, label=label, source_refs=[], observable_events=[], coverage='declared',
                  boundary_notes='Curated relationship; does not establish a delivered message.'))


node('app', 'Tax application', 'Whole running application and static implementation atlas.', None, 'subsystem', 'app', 'process', ['lib/tax/application.ex', 'lib/tax.ex'])
for id, title, summary in [
    ('web', 'Web / interaction', 'Endpoint, routing, LiveView and renderers.'),
    ('runtime', 'OTP runtime', 'Actual shared services, supervision and bounded experiments.'),
    ('observation', 'Observation', 'Journal, read seams, sampling and retained evidence.'),
    ('core', 'Functional core', 'Pure transitions, models, input and projection functions.'),
    ('knowledge', 'Knowledge / source', 'Curated cards, discovery, atlas and source associations.'),
    ('lab', 'Fenced-work lab', 'Opt-in bounded local execution; never a production cluster.'),
    ('tooling', 'Build / validation', 'Build configuration, generated data, tests and documentation.'),
    ('templates', 'Mechanism library', 'Existing educational workbench templates, not running instances.')]:
    node(id, title, summary, kind='subsystem')
role('web.endpoint', 'Endpoint', 'Local Phoenix listener and endpoint supervisor.', 'web', 'lib/tax_web/endpoint.ex')
role('web.session', 'Atlas sessions', 'Bounded registered connected atlas sessions.', 'web', 'lib/tax_web/live/atlas_live.ex', runtime='aggregate')
node('web.workbench', 'Workbench', 'Original per-card model and disposable experiments.', 'web', 'library', files=['lib/tax_web/live/workbench_live.ex'], templates=['liveview'])
node('web.renderer', 'Renderer / routing', 'Atlas and legacy presentation; code-only.', 'web', 'library', files=['lib/tax_web/router.ex', 'lib/tax_web/components/layouts.ex', 'assets/js/atlas/entry.mjs', 'assets/js/app.js', 'assets/js/workbench.mjs', 'assets/css/app.css'])
role('runtime.ledger', 'Shared Ledger', 'Serialized actual admission state.', 'runtime', 'lib/tax/runtime/ledger.ex', templates=['admission','genserver'])
role('runtime.registry', 'Registry', 'Local registry supervisor and registered keys.', 'runtime', None, templates=['registry'])
role('runtime.pubsub', 'PubSub', 'Local event distribution service.', 'runtime', None, templates=['pubsub'])
role('runtime.tasks', 'Task supervisor', 'Actual bounded children.', 'runtime', 'lib/tax/runtime/run_worker.ex', templates=['task','supervisor'])
node('runtime.experiments', 'Disposable experiments', 'Local fixture adapters and run manifest; not shared lab.', 'runtime', 'library', files=['lib/tax/runtime/experiments.ex','lib/tax/runtime/run.ex','lib/tax/runtime/delivery.ex'], templates=['delivery','task','supervisor','registry','pubsub'])
role('observation.journal', 'Journal', 'Bounded legacy observation history.', 'observation', 'lib/tax/runtime/journal.ex', templates=['journal'])
role('observation.sampler', 'Atlas sampler', 'Shared bounded point samples and frame fanout.', 'observation', 'lib/tax/atlas/sampler.ex')
node('observation.adapters', 'Observation adapters', 'Explicit read-only probes and observation validation.', 'observation', 'library', files=['lib/tax/runtime/observe.ex','lib/tax/runtime/local_observation.ex','lib/tax/atlas/self.ex'])
role('observation.capture', 'Lab capture', 'Bounded retained owner records and replay prefix.', 'observation', 'lib/tax/atlas/capture.ex')
for f in sorted((ROOT/'lib/tax/core').glob('*.ex')):
    id = f.stem
    templates = [x['id'] for x in CAT['mechanisms'] if any(y['path']==str(f.relative_to(ROOT)) for y in x['sources'])]
    node('core.'+id, id.replace('_',' ').title(), 'Pure code; no dedicated live process.', 'core', 'library', files=[str(f.relative_to(ROOT))], templates=templates)
for id, title, files in [('catalog','Catalog',['lib/tax/knowledge/catalog.ex']),('discovery','Discovery and matching',['lib/tax/knowledge/discovery.ex','lib/tax/knowledge/extractor.ex','lib/tax/knowledge/matcher.ex']),('atlas','Atlas descriptor',['lib/tax/atlas/descriptor.ex','scripts/build_atlas.py']),('sources','Source resolver',['lib/tax/atlas/source_links.ex'])]:
    node('knowledge.'+id,title,'Curated static knowledge and exact source references.','knowledge','library',files=files)
for id,title,file,summary in [
    ('controller','Controller','controller.ex','Run context, commands and bounded jobs.'),
    ('runs','Run supervisor','supervisor.ex','One temporary run tree.'),
    ('pool','Pool','pool.ex','Permits bound to worker attempt and monitored owner.'),
    ('store','Store','store.ex','Atomic authority and effect owner.'),
    ('channel','Channel','channel.ex','Explicit asynchronous delivery, hold and reply suppression.'),
    ('worker-a','Worker A','worker.ex','Actual local attempt state machine.'),
    ('worker-b','Worker B','worker.ex','Actual local attempt state machine.')]:
    role('lab.'+id,title,summary,'lab','lib/tax/lab/'+file)
role('lab.authority','Authority','Activation at Store is the fencing boundary.','lab','lib/tax/lab/store.ex',physical='lab.store',templates=['fence'])
role('lab.sink','Sink','Same physical Store; authoritative effect record.','lab','lib/tax/lab/store.ex',physical='lab.store',templates=['fence','delivery'])
node('lab.logic','Store transition kernel','Pure exact-epoch, attempt and payload guards.','lab','library',files=['lib/tax/lab/store_logic.ex','lib/tax/lab/storage.ex','lib/tax/lab/scenarios.ex'])
for id,title in [('build','Build and configuration'),('scripts','Generation / QC scripts'),('tests','Tests'),('artifacts','Generated artifacts'),('docs','Documentation'),('experiments','External experiment inputs')]:
    node('tooling.'+id,title,'Static implementation or review material.','tooling','artifact')
for card in CAT['mechanisms']:
    node('template.'+card['id'],card['title'],card['description'],'templates','template',files=[s['path'] for s in card['sources']],templates=[card['id']])

for a,b,k,l in [
    ('app','web.endpoint','supervises','Endpoint child'),('app','runtime.ledger','supervises','Ledger child'),('app','runtime.registry','supervises','Registry child'),('app','runtime.pubsub','supervises','PubSub child'),('app','runtime.tasks','supervises','Task supervisor child'),('app','observation.journal','supervises','Journal child'),('app','observation.sampler','supervises','Shared sampler child'),('app','lab.controller','supervises','Optional lab supervision boundary'),('web.endpoint','web.session','dependency','Live connection'),('web.session','observation.sampler','reads','Read shared frame'),('observation.sampler','web.session','publishes','Sample notification'),('observation.adapters','observation.journal','writes','Append accepted legacy observation'),('runtime.ledger','core.admission','calls','Pure admission step'),('runtime.ledger','observation.adapters','calls','Heartbeat report'),('runtime.experiments','runtime.tasks','calls','Disposable execution'),('web.workbench','runtime.experiments','calls','Execute bounded fixture'),('web.workbench','knowledge.catalog','reads','Select curated card'),('web.workbench','knowledge.discovery','reads','Candidate review'),('web.renderer','web.session','dependency','Render atlas state'),('knowledge.discovery','knowledge.catalog','reads','Catalog matching'),('knowledge.atlas','knowledge.sources','calls','Resolve source anchors'),('web.session','lab.controller','calls','Validated typed controls'),('lab.controller','lab.runs','calls','Start/stop temporary run'),('lab.controller','lab.pool','calls','Reserve permit'),('lab.controller','lab.authority','calls','Activate exact authority'),('lab.authority','lab.store','same_physical','One owner'),('lab.sink','lab.store','same_physical','One owner'),('lab.store','lab.logic','calls','Atomic transition'),('lab.channel','lab.sink','writes','Forward correlated request'),('lab.sink','lab.channel','messages','Correlated result'),('lab.controller','observation.capture','calls','Reset baseline'),('lab.pool','observation.capture','publishes','Permit observations'),('lab.store','observation.capture','publishes','Activation/effect observations'),('lab.channel','observation.capture','publishes','Envelope observations')]:
    edge(a,b,k,l)
for worker in ['lab.worker-a','lab.worker-b']:
    edge('lab.runs',worker,'supervises','Run worker')
    edge('lab.controller',worker,'calls','Grant/dispatch')
    edge(worker,'lab.channel','messages','Write request')
    edge('lab.channel',worker,'messages','Forward reply')
    edge(worker,'lab.pool','calls','Release permit')
    edge(worker,'observation.capture','publishes','Attempt observations')
for child in ['lab.pool','lab.store','lab.channel']:
    edge('lab.runs',child,'supervises','Run child')
for n in N:
    if n['parent_id']: edge(n['parent_id'],n['id'],'contains','Semantic containment')
    if n['kind'] != 'template':
        for t in n['template_refs']: edge(n['id'],'template.'+t,'realizes' if n['runtime_kind']!='none' else 'related','Template association (not runtime evidence)')

# Fixed typed capabilities. Target incarnation is required for all non-reset mutations.
def cap(id,target,args,confirm=False):
    C.append(dict(id=id,targets=[target],allowed_mode='live',args=args,confirmation=confirm,source_refs=[]))
    next(n for n in N if n['id']==target)['capabilities'].append(id)
job={'job_id':{'type':'string','max':32}}
worker={'worker_id':{'type':'enum','values':['a','b']}}
cap('reset_lab','lab.controller',{'profile':{'type':'enum','values':['volatile','synced-file']}},True)
cap('submit_job','lab.controller',{**job,'payload':{'type':'string','max':64}})
cap('surge_load','lab.controller',{'count':{'type':'integer','min':1,'max':8}})
cap('set_capacity','lab.pool',{'value':{'type':'integer','min':1,'max':4}})
for name in ['pause_worker','resume_worker','crash_worker']:
    for w in ['a','b']: cap(name,'lab.worker-'+w,{},name=='crash_worker')
for name in ['hold_next_request','drop_next_reply']: cap(name,'lab.channel',worker)
cap('release_held_request','lab.channel',{'message_id':{'type':'string','max':64}})
cap('transfer_authority','lab.authority',{**job,**worker})
cap('restart_sink','lab.sink',{},True)
cap('run_scenario','lab.controller',{'scenario_id':{'type':'enum','values':['S01','S02','S03','S05','S06','S07']}})
cap('cancel_scenario','lab.controller',{})
for name in ['dispatch_granted','reconcile','retry_authorized']:
    for w in ['a','b']: cap(name,'lab.worker-'+w,job)

# Complete file inventory, with explicit categorization rules for non-runtime files.
# Generated artifacts have coverage only, avoiding content hash cycles.
exclude={'.git','deps','_build','doc','cover','.elixir_ls','__pycache__','node_modules','evidence-local','.pytest_cache','.venv','venv'}
generated={'MANIFEST.json','priv/catalog/atlas.json','priv/catalog/machinery.json','priv/catalog/discovery.json','preview/index.html','preview/frames.json','preview/atlas.html'}
paths=[]
for f in sorted(ROOT.rglob('*')):
    r=f.relative_to(ROOT); p=r.as_posix()
    if not f.is_file() or f.is_symlink() or any(x in exclude for x in r.parts) or f.suffix in {'.pyc','.plt','.ez','.hash'} or f.name.startswith('.env') or p.startswith('priv/static/assets/app.') or p=='erl_crash.dump': continue
    paths.append(p)
paths=sorted(set(paths)|generated)
byid={n['id']:n for n in N}
for p in paths:
    owners=[n['id'] for n in N if p in n['files']]
    if not owners:
        owner = ('tooling.tests' if p.startswith('test/') else 'tooling.scripts' if p.startswith('scripts/') else 'tooling.experiments' if p.startswith('experiments/') else 'tooling.docs' if p.endswith('.md') else 'tooling.artifacts' if p.startswith(('priv/','preview/')) or p=='MANIFEST.json' else 'web.renderer' if p.startswith('assets/') or p.startswith('lib/tax_web/') else 'knowledge.atlas' if p.startswith('lib/tax/atlas/') else 'lab.logic' if p.startswith('lib/tax/lab/') else 'tooling.build')
        owners=[owner]; byid[owner]['files'].append(p)
    generated_only=p in generated or not (ROOT/p).is_file()
    associations=[]
    if not generated_only:
        raw=(ROOT/p).read_bytes()
        try: lines=raw.decode().splitlines()
        except UnicodeDecodeError: lines=[]
        if lines:
            # Actual exact excerpts, not parser-derived whole function claims.
            anchors=[(0,'file')]
            if p.endswith(('.ex','.exs','.py','.mjs','.js')):
                for i,line in enumerate(lines):
                    m=re.match(r'^\s*(?:defmodule|defp?|defmacro|defmacrop|class|function|export function)\s+([\w.!?]+)',line)
                    if m: anchors.append((i,m.group(1)))
            seen={}
            for i,sym in anchors:
                seen[sym]=seen.get(sym,0)+1
                sid='source:'+p+':'+sym+':'+str(seen[sym])
                end=min(len(lines),i+14)
                record=dict(id=sid,path=p,symbol=sym,start=i+1,end=end,sha256=hashlib.sha256(raw).hexdigest(),excerpt='\n'.join(lines[i:end]),nodes=owners)
                S.append(record); associations.append(sid)
    for owner in owners:
        byid[owner]['source_refs'].extend(associations)
    P.append(dict(path=p,nodes=owners,source_refs=associations,coverage='generated artifact' if generated_only else 'mapped file'))
for e in E:
    e['source_refs']=list(dict.fromkeys(byid[e['from']['node']]['source_refs'][:1]+byid[e['to']['node']]['source_refs'][:1]))
for c in C:
    c['source_refs']=byid[c['targets'][0]]['source_refs'][:1]
physical=[]
for id in sorted({n['physical_id'] for n in N if n['physical_id']}):
    members=[n for n in N if n['physical_id']==id]
    physical.append(dict(id=id,adapter_key=id,logical_ids=[n['id'] for n in members],runtime_kind=members[0]['runtime_kind'],dynamic=False,metric_defs=[{'id':'memory','unit':'bytes','kind':'gauge'},{'id':'message_queue_len','unit':'messages','kind':'gauge'},{'id':'reductions','unit':'reductions','kind':'counter'}],coverage='bounded sample'))
for parent in N:
    children=[n for n in N if n['parent_id']==parent['id']]
    for i,n in enumerate(children): n['layout']={'x':20+(i%3)*260,'y':30+(i//3)*110,'w':230,'h':82}
N[0]['layout']={'x':20,'y':20,'w':230,'h':82}
D=dict(schema_version='1.0.0',project={'id':'tax','title':'Tax / Living codebase atlas'},catalog_revision=CAT['revision'],nodes=N,edges=E,sources=S,physical_roles=physical,capabilities=C,atomic_groups=[{'id':'store-boundary','physical_id':'lab.store','members':['lab.store','lab.authority','lab.sink'],'reason':'Authority activation and effects share one serialized owner.'}],coverage=P,scenarios=[{'id':id,'title':name,'required_profile':profile} for id,name,profile in [('S01','Clean job',None),('S02','Stale authority before B writes',None),('S03','Lost reply and reuse',None),('S05','Pause and worker replacement',None),('S06','Bounded queue and capacity',None),('S07','Synced-file restart','synced-file')]],laws=[])
D['descriptor_revision']='sha256:'+hashlib.sha256(json.dumps(D,sort_keys=True,ensure_ascii=False).encode()).hexdigest()
assert len(byid)==len(N) and len({e['id'] for e in E})==len(E)
assert all(n['parent_id'] is None or n['parent_id'] in byid for n in N)
assert all(e['from']['node'] in byid and e['to']['node'] in byid for e in E)
OUT.write_text(json.dumps(D,indent=2,ensure_ascii=False)+'\n')
print(f'Atlas: {len(N)} nodes, {len(E)} edges, {len(S)} source excerpts, {len(P)} file mappings')
