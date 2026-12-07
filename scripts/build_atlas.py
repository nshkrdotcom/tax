#!/usr/bin/env python3
"""Generate the curated atlas. No execution, remote IO, or inferred runtime roles."""
import hashlib
import json
import re
from atlas_fixture import frames, sequences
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
role('web.session', 'Connected sessions and runs', 'Bounded registered atlas and workbench sessions, disposable tasks.', 'web', 'lib/tax_web/live/atlas_live.ex', runtime='aggregate', templates=['liveview','registry'])
node('web.workbench', 'Workbench', 'Original per-card model and disposable experiments.', 'web', 'library', files=['lib/tax_web/live/workbench_live.ex'], templates=['liveview'])
node('web.renderer', 'Renderer / routing', 'Atlas and legacy presentation; code-only.', 'web', 'library', files=['lib/tax_web/router.ex', 'lib/tax_web/components/layouts.ex', 'assets/js/atlas/entry.mjs', 'assets/js/app.js', 'assets/js/workbench.mjs', 'assets/css/app.css', 'lib/tax/atlas/transport.ex'])
role('runtime.ledger', 'Shared Ledger', 'Serialized actual admission state.', 'runtime', 'lib/tax/runtime/ledger.ex', templates=['admission','genserver'])
role('runtime.registry', 'Registry', 'Local registry supervisor and registered keys.', 'runtime', None, templates=['registry'])
role('runtime.pubsub', 'PubSub', 'Local event distribution service.', 'runtime', None, templates=['pubsub'])
role('runtime.tasks', 'Task supervisor', 'Actual bounded children.', 'runtime', 'lib/tax/runtime/run_worker.ex', templates=['task','supervisor'])
node('runtime.experiments', 'Disposable experiments', 'Local fixture adapters and run manifest; not shared lab.', 'runtime', 'library', files=['lib/tax/runtime/experiments.ex','lib/tax/runtime/run.ex','lib/tax/runtime/delivery.ex'], templates=['delivery','task','supervisor','registry','pubsub'])
role('observation.journal', 'Journal', 'Bounded legacy observation history.', 'observation', 'lib/tax/runtime/journal.ex', templates=['journal'])
role('observation.sampler', 'Atlas sampler', 'Shared bounded point samples and frame fanout.', 'observation', 'lib/tax/atlas/sampler.ex')
node('observation.adapters', 'Observation adapters', 'Explicit read-only probes and observation validation.', 'observation', 'library', files=['lib/tax/runtime/observe.ex','lib/tax/runtime/local_observation.ex','lib/tax/atlas/self.ex'])
node('observation.evidence', 'Evidence and laws', 'Pure scoped checks of the selected retained prefix; no universal proof.', 'observation', 'library', files=['lib/tax/atlas/evidence.ex'])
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
    templates = {'controller':['admission','genserver'], 'runs':['supervisor'],
                 'pool':['admission','genserver'], 'store':['fence','genserver'],
                 'channel':['delivery','genserver'], 'worker-a':['fence','delivery'],
                 'worker-b':['fence','delivery']}
    role('lab.'+id,title,summary,'lab','lib/tax/lab/'+file,templates=templates[id])
role('lab.run', 'Active run tree', 'Actual temporary supervisor child, when a run exists.', 'lab', 'lib/tax/lab/supervisor.ex', templates=['supervisor'])
role('lab.authority','Authority','Activation at Store is the fencing boundary.','lab','lib/tax/lab/store.ex',physical='lab.store',templates=['fence'])
role('lab.sink','Sink','Same physical Store; authoritative effect record.','lab','lib/tax/lab/store.ex',physical='lab.store',templates=['fence','delivery'])
node('lab.logic','Store transition kernel','Pure exact-epoch, attempt and payload guards.','lab','library',files=['lib/tax/lab/store_logic.ex','lib/tax/lab/storage.ex','lib/tax/lab/scenarios.ex'])
for id,title in [('build','Build and configuration'),('scripts','Generation / QC scripts'),('tests','Tests'),('artifacts','Generated artifacts'),('docs','Documentation'),('experiments','External experiment inputs')]:
    node('tooling.'+id,title,'Static implementation or review material.','tooling','artifact')
for card in CAT['mechanisms']:
    node('template.'+card['id'],card['title'],card['description'],'templates','template',files=[s['path'] for s in card['sources']],templates=[card['id']])
    N[-1]['template_metadata'] = {k: card[k] for k in ('runtime','family','lenses','assumptions','provenance','laws')}
    N[-1]['template_metadata']['flow'] = {'initial': card['initial'], 'transitions': [f"{e['source']} → {e['target']}: {e['label']}" for e in card['edges']]}

for a,b,k,l in [
    ('app','web.endpoint','supervises','Endpoint child'),('app','runtime.ledger','supervises','Ledger child'),('app','runtime.registry','supervises','Registry child'),('app','runtime.pubsub','supervises','PubSub child'),('app','runtime.tasks','supervises','Task supervisor child'),('app','observation.journal','supervises','Journal child'),('app','observation.sampler','supervises','Shared sampler child'),('app','lab.controller','supervises','Optional lab supervision boundary'),('web.endpoint','web.session','dependency','Live connection'),('web.session','observation.sampler','reads','Read shared frame'),('observation.sampler','web.session','publishes','Sample notification'),('observation.adapters','observation.journal','writes','Append accepted legacy observation'),('runtime.ledger','core.admission','calls','Pure admission step'),('runtime.ledger','observation.adapters','calls','Heartbeat report'),('runtime.experiments','runtime.tasks','calls','Disposable execution'),('web.workbench','runtime.experiments','calls','Execute bounded fixture'),('web.workbench','knowledge.catalog','reads','Select curated card'),('web.workbench','knowledge.discovery','reads','Candidate review'),('web.renderer','web.session','dependency','Render atlas state'),('knowledge.discovery','knowledge.catalog','reads','Catalog matching'),('knowledge.atlas','knowledge.sources','calls','Resolve source anchors'),('web.session','lab.controller','calls','Validated typed controls'),('lab.controller','lab.runs','calls','Start/stop temporary run'),('lab.controller','lab.pool','calls','Reserve permit'),('lab.controller','lab.authority','calls','Activate exact authority'),('lab.authority','lab.store','same_physical','One owner'),('lab.sink','lab.store','same_physical','One owner'),('lab.store','lab.logic','calls','Atomic transition'),('lab.channel','lab.sink','writes','Forward correlated request'),('lab.sink','lab.channel','messages','Correlated result'),('lab.controller','observation.capture','calls','Reset baseline'),('lab.pool','observation.capture','publishes','Permit observations'),('lab.store','observation.capture','publishes','Activation/effect observations'),('lab.channel','observation.capture','publishes','Envelope observations')]:
    edge(a,b,k,l)
for worker in ['lab.worker-a','lab.worker-b']:
    edge('lab.run',worker,'supervises','Run worker')
    edge('lab.controller',worker,'calls','Grant, dispatch and worker lifecycle control')
    edge(worker,'lab.controller','messages','Attempt terminal report')
    edge(worker,'lab.channel','messages','Write request')
    edge('lab.channel',worker,'messages','Forward reply')
    edge(worker,'lab.pool','calls','Release permit')
    edge(worker,'lab.store','reads','Reconcile by effect lookup')
    edge(worker,'observation.capture','publishes','Attempt observations')
edge('lab.controller','lab.channel','calls','Install fault rule / release held request')
edge('lab.controller','lab.sink','calls','Quiescent Store replacement')
for child in ['lab.pool','lab.store','lab.channel']:
    edge('lab.run',child,'supervises','Run child')
edge('lab.runs','lab.run','supervises','Temporary run supervisor')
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
cap('run_scenario','lab.controller',{'scenario_id':{'type':'enum','values':[f'S{i:02}' for i in range(1,10)]}})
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
                    if p.startswith('lib/tax/lab/') and p.endswith('.ex'):
                        # Literal emission site, where a kind is passed to report/emit.
                        # Dynamic kinds retain their explicit function mapping below.
                        for kind in re.findall(r'"([a-z][a-z0-9_]+)"', line):
                            if re.search(r'(?:report|Capture\.emit)\(', line) or (line.strip() == f'"{kind}",' and any('Capture.emit(' in x or 'report(' in x for x in lines[max(0, i-5):i])):
                                if kind not in ('lab', 'a', 'b'):
                                    anchors.append((i, 'event_' + kind))
                    if p == 'lib/tax/lab/store_logic.ex':
                        for expr, symbol in [('r.payload != payload ->', 'guard_matching_payload'), ('r.effect != nil ->', 'guard_effect_reuse'), ('not authorized?(r, epoch, attempt, owner) ->', 'guard_exact_authority'), ('not valid_write?(s, run, scope, key, payload) ->', 'guard_write_scope')]:
                            if line.strip() == expr: anchors.append((i,symbol))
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
# Curated boundary anchors. A lexical anchor is an exact excerpt, not a full AST body.
by_symbol = {}
for source in S:
    by_symbol.setdefault((source['path'], source['symbol']), []).append(source['id'])
def anchors(path, *symbols):
    return list(dict.fromkeys(ref for symbol in symbols for ref in by_symbol.get((path,symbol), [])))
def lab_anchor(file, *symbols):
    return anchors('lib/tax/lab/'+file+'.ex', *symbols)
def atlas_anchor(file, *symbols):
    return anchors('lib/tax/atlas/'+file+'.ex', *symbols)

boundary = {
    'lab.channel:writes:lab.sink': (['request_forwarded','store_received','write_gate_blocked'], lab_anchor('channel','forward') + lab_anchor('store','commit_write')),
    'lab.sink:messages:lab.channel': (['effect_committed','duplicate_reused','write_rejected','store_result_received','store_unknown_received'], lab_anchor('store','handle_continue') + lab_anchor('channel','handle_info')),
    'lab.controller:calls:lab.authority': (['authority_activated'], lab_anchor('controller','activate_grant')+lab_anchor('store_logic','activate')),
    'lab.controller:calls:lab.pool': (['permit_acquired','permit_rejected','permit_released','resize_rejected','capacity_changed'], lab_anchor('controller','grant','dispatch_owner','activate_grant','complete_grant')+lab_anchor('pool','handle_call','reject_acquire','controller_edge')),
    'lab.controller:calls:lab.channel': (['rule_installed','release_command_applied','release_rejected'], lab_anchor('controller','dispatch_owner')+lab_anchor('channel','handle_call','controller_edge')),
    'lab.controller:calls:lab.sink': (['store_restart_expected','store_reopened','store_replacement_blocked'], lab_anchor('controller','restart_store','replace_store')+lab_anchor('store','handle_call','init')+lab_anchor('channel','handle_call')),
}
for w in ('a','b'):
    boundary[f'lab.worker-{w}:messages:lab.channel'] = (['request_sent','channel_received','message_held','message_released','ingress_rejected'],lab_anchor('worker','handle_event')+lab_anchor('channel','handle_cast'))
    boundary[f'lab.channel:messages:lab.worker-{w}'] = (['reply_forwarded','message_dropped','reply_observed','outcome_unknown'],lab_anchor('channel','handle_info','deliver_result','notify_unknown')+lab_anchor('worker','handle_event','matching_reply?'))
    boundary[f'lab.controller:calls:lab.worker-{w}'] = (['job_admitted','dispatch_received','worker_suspended','worker_resumed','worker_down'], lab_anchor('controller','complete_grant','worker_command','worker_control')+lab_anchor('worker','handle_event'))
    boundary[f'lab.worker-{w}:calls:lab.pool'] = (['permit_released'], lab_anchor('worker','finish')+lab_anchor('pool','handle_call','release_edge'))
    boundary[f'lab.worker-{w}:messages:lab.controller'] = (['job_terminal_reported'],lab_anchor('worker','finish')+lab_anchor('controller','handle_info'))
    boundary[f'lab.worker-{w}:reads:lab.store'] = (['effect_lookup','attempt_reconciled','reconcile_unresolved'], lab_anchor('worker','handle_event','finish')+lab_anchor('store','handle_call','lookup_edge'))
for e in E:
    a,b=e['from']['node'],e['to']['node']
    if e['id'] in boundary:
        kinds, refs=boundary[e['id']]
        e.update(source_refs=refs,observable_events=kinds,coverage='owner reports',boundary_notes='Named owner boundary; accepted event records establish observations, not declaration or send alone.')
    else:
        e['source_refs']=list(dict.fromkeys(byid[a]['source_refs'][:1]+byid[b]['source_refs'][:1]))
    e['from']['port']='out:'+e['kind']+':'+b
    e['to']['port']='in:'+e['kind']+':'+a
    for side in ('from','to'):
        ports=byid[e[side]['node']]['ports']
        if e[side]['port'] not in ports:
            ports.append(e[side]['port'])
command_symbols={'reset_lab':'do_dispatch','submit_job':'queue','surge_load':'do_dispatch','set_capacity':'dispatch','hold_next_request':'dispatch','drop_next_reply':'dispatch','release_held_request':'dispatch','transfer_authority':'grant','restart_sink':'restart_store','run_scenario':'do_dispatch','cancel_scenario':'do_dispatch','dispatch_granted':'worker_command','retry_authorized':'worker_command','reconcile':'worker_command','pause_worker':'worker_control','resume_worker':'worker_control','crash_worker':'worker_control'}
for c in C:
    c['source_refs']=lab_anchor('controller',command_symbols[c['id']], 'validate_request')
    c['required_context']=['vm_id','descriptor_revision','run_id','target_incarnation']
    if c['id']=='transfer_authority':
        c['source_refs']+=lab_anchor('controller','secondary_target','activate_grant')+lab_anchor('store_logic','activate')
        c['required_context'].append('expected_worker_incarnation_id')
    c['acknowledgement']='Operation acknowledgement is separate from domain outcome.'
    c['source_refs']=list(dict.fromkeys(c['source_refs']))

EVENTS={}
for role, file, entries in [
    ('lab.controller','controller',{'run_ready':'do_dispatch','run_blocked':'block','command_accepted':'record_command','command_acknowledged':'record_command','command_owner_observed':'observe_command','command_observed':'observe_command','command_requested':'record_command','command_rejected':'record_command','command_intent_rejected':'reject_intent','command_unknown':'record_command','job_queued':'queue','queue_rejected':'queue','job_admitted':'complete_grant','job_terminal_reported':'handle_info','scenario_started':'do_dispatch','scenario_cancelled':'do_dispatch','scenario_completed':'advance','scenario_step_observed':'advance','scenario_failed':'scenario_failed','worker_suspended':'worker_control','worker_resumed':'worker_control','worker_down':'worker_control','worker_restarted':'handle_info','store_restart_expected':'replace_store','store_reopened':'replace_store','store_replacement_blocked':'replace_store'}),
    ('lab.pool','pool',{'permit_acquired':'handle_call','permit_rejected':'reject_acquire','permit_released':'handle_call','resize_rejected':'handle_call','capacity_changed':'handle_call'}),
    ('lab.store','store',{'authority_activated':'handle_continue','effect_lookup':'handle_call','store_received':'commit_write','write_gate_blocked':'handle_info','effect_committed':'handle_continue','duplicate_reused':'handle_continue','write_rejected':'handle_continue'}),
    ('lab.channel','channel',{'rule_installed':'handle_call','channel_received':'receive_envelope','message_held':'receive_envelope','ingress_rejected':'handle_cast','message_released':'handle_call','release_command_applied':'handle_call','release_rejected':'handle_call','request_forwarded':'forward','store_result_received':'handle_info','store_unknown_received':'handle_info','reply_forwarded':'deliver_result','message_dropped':'deliver_result','outcome_unknown':'notify_unknown','store_unavailable':'handle_info'}),
    *[(f'lab.worker-{w}','worker',{'job_admitted':'handle_event','dispatch_received':'handle_event','request_sent':'handle_event','attempt_timeout':'handle_event','outcome_unknown':'handle_event','reply_observed':'finish','attempt_reconciled':'finish','reconcile_unresolved':'handle_event','worker_restarted':'handle_event'}) for w in ('a','b')]
]:
    EVENTS[role]={kind:{'source_refs':lab_anchor(file,'event_'+kind) or lab_anchor(file,symbol),'owner_role':role} for kind,symbol in {**entries,'snapshot':'view'}.items()}
LAW_LABELS = ['Capacity and unique permits','Monotonic activation','Exact commit authority','At most one effect','Matching worker evidence','Conflict preserves record','Supported persistence']
for e in E:
    if e['id'] in boundary:
        roles = {byid[e[side]['node']]['physical_id'] for side in ('from','to')}
        refs = [ref for role in roles if role in EVENTS for kind in e['observable_events'] for ref in EVENTS[role].get(kind, {}).get('source_refs', [])]
        e['source_refs'] = sorted(set(e['source_refs'] + refs))
LAWS=[dict(id=f'L{i+1}',title=label,scope='Selected run / epoch / prefix',method='Scoped boundary and point predicates',source_refs=atlas_anchor('evidence','check')+lab_anchor(file,*symbols)) for i,(label,file,symbols) in enumerate(zip(LAW_LABELS,['pool','store_logic','store_logic','store_logic','worker','store_logic','storage'],[('handle_call',),('activate',),('commit','authorized?'),('commit',),('matching_reply?','finish'),('commit',),('write','read')]))]
# Widgets are associated with concrete renderer functions, owner bindings and explicit dispositions.
widget_symbols={1:'render',2:'render',3:'search',4:'nav',5:'tree',6:'metricStrip',7:'render',8:'graph',9:'graph',10:'graph',11:'detail',12:'graph',13:'inspector',14:'instanceRows',15:'roleWidgets',16:'roleWidgets',17:'sourceCard',18:'sources',19:'realizationPanel',20:'detail',21:'detail',22:'timeline',23:'timeline',24:'timeline',25:'roleWidgets',26:'lawPanel',27:'metricStrip',28:'history',29:'roleWidgets',30:'roleWidgets',31:'roleWidgets',32:'roleWidgets',33:'controls',34:'roleWidgets',35:'controls',36:'controls',37:'timeline',38:'roleWidgets',39:'candidateReview',40:'coverage',41:'timeline',42:'render',43:'roleWidgets',44:'instanceRows',45:'roleWidgets'}
WIDGETS=[]
for num,symbol in widget_symbols.items():
    refs=anchors('assets/js/atlas/entry.mjs',symbol)
    WIDGETS.append(dict(id=f'UI{num:02}',binding=symbol,source_refs=refs,coverage='renderer mapping' if refs else 'not implemented',verification='host validation required'))
ASSOCIATIONS=[]
for kind,rows in [('node',N),('edge',E),('command',C),('law',LAWS),('widget',WIDGETS)]:
    for row in rows:
        for ref in row['source_refs']:
            ASSOCIATIONS.append(dict(subject_kind=kind,subject_id=row['id'],anchor_id=ref,relation='implements'))
for role,kinds in EVENTS.items():
    for kind,meta in kinds.items():
        for ref in meta['source_refs']:
            ASSOCIATIONS.append(dict(subject_kind='event',subject_id=role+':'+kind,anchor_id=ref,relation='emits'))
for e in E:
    for side in ('from','to'):
        for ref in e['source_refs']:
            ASSOCIATIONS.append(dict(subject_kind='port',subject_id=e[side]['node']+':'+e[side]['port'],anchor_id=ref,relation='boundary' if e['id'] in boundary else 'declared'))
# Preserve AST provenance. Never map a stale AST range to changed bytes.
discovery = json.loads((ROOT/'priv/catalog/discovery.json').read_text())
files_by_id = {f['id']: f for f in discovery['files']}
symbols_by_id = {s['id']: s for s in discovery['symbols']}
facts_by_id = {f['id']: f for f in discovery['facts']}
CANDIDATES = []
for candidate in discovery['candidates']:
    symbol = symbols_by_id[candidate['symbol_id']]
    file = files_by_id[symbol['file_id']]
    path = ROOT/file['path']
    matches = path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest() == file['sha256']
    refs = []
    if matches:
        for fact_id in candidate['matched']:
            fact = facts_by_id[fact_id]
            if fact['file_id'] != file['id'] or fact['sha256'] != file['sha256']:
                continue
            covering = [a for a in S if a['path']==file['path'] and a['start']<=fact['start'] and a['end']>=fact['end']]
            if covering:
                refs.append(max(covering, key=lambda a: a['start'])['id'])
    row = dict(id=candidate['id'], mechanism=candidate['mechanism'], symbol=symbol['name'],
               path=file['path'], start=symbol['start'], end=symbol['end'],
               revision=discovery['revision'], parser=discovery['parser'],
               source_status='matching bytes' if matches else 'stale or missing source',
               status=candidate['status'], score=candidate['score'], missing=candidate['missing'],
               matched=candidate.get('matched', []), contradictions=candidate.get('contradictions', []),
               unresolved=candidate['unresolved'], source_refs=sorted(set(refs)))
    CANDIDATES.append(row)
    for ref in row['source_refs']:
        ASSOCIATIONS.append(dict(subject_kind='candidate', subject_id=row['id'], anchor_id=ref, relation='matched AST evidence'))
GUARDS=[]
for id, file, symbols in [('exact-authority','store_logic',('guard_exact_authority','authorized?')),
                           ('matching-payload','store_logic',('guard_matching_payload',)),
                           ('effect-reuse','store_logic',('guard_effect_reuse',)),
                           ('pool-capacity','pool',('event_permit_rejected','event_resize_rejected','reject_acquire','handle_call')),
                           ('queue-capacity','controller',('queue','event_queue_rejected')),
                           ('activation-epoch','store_logic',('current_epoch?',)),
                           ('write-scope','store_logic',('guard_write_scope','valid_write?')),
                           ('matching-reply','worker',('matching_reply?',)),
                           ('command-context','controller',('validate_request',)),
                           ('secondary-incarnation','controller',('secondary_target',))]:
    refs=lab_anchor(file,*symbols)
    targets = ['lab.worker-a', 'lab.worker-b'] if file == 'worker' else ['lab.controller'] if file == 'controller' else ['lab.pool'] if file == 'pool' else ['lab.store', 'lab.authority', 'lab.sink']
    GUARDS.append(dict(id=id, source_refs=refs, targets=targets))
    for ref in refs:
        ASSOCIATIONS.append(dict(subject_kind='guard',subject_id=id,anchor_id=ref,relation='guard implementation'))
physical=[]
for id in sorted({n['physical_id'] for n in N if n['physical_id']}):
    members=[n for n in N if n['physical_id']==id]
    physical.append(dict(id=id,adapter_key=id,logical_ids=[n['id'] for n in members],runtime_kind=members[0]['runtime_kind'],dynamic=id in ('web.session','runtime.tasks'),metric_defs=[{'id':'memory','unit':'bytes','kind':'gauge'},{'id':'message_queue_len','unit':'messages','kind':'gauge'},{'id':'reductions','unit':'reductions','kind':'counter'}],coverage='bounded sample'))
for parent in N:
    children=[n for n in N if n['parent_id']==parent['id']]
    for i,n in enumerate(children): n['layout']={'x':20+(i%3)*260,'y':30+(i//3)*110,'w':230,'h':82}
N[0]['layout']={'x':20,'y':20,'w':230,'h':82}
D=dict(schema_version='1.0.0',project={'id':'tax','title':'Tax / Living codebase atlas'},catalog_revision=CAT['revision'],nodes=N,edges=E,sources=S,physical_roles=physical,capabilities=C,atomic_groups=[{'id':'store-boundary','physical_id':'lab.store','members':['lab.store','lab.authority','lab.sink'],'reason':'Authority activation and effects share one serialized owner.'}],coverage=P,scenarios=[{'id':id,'title':name,'required_profile':profile} for id,name,profile in [('S01','Clean job',None),('S02','Stale authority before B writes',None),('S03','Lost reply and reuse',None),('S04','Conflicting requests',None),('S05','Pause and worker replacement',None),('S06','Bounded queue and capacity',None),('S07','Synced-file restart','synced-file'),('S08','Unavailable worker probe',None),('S09','Reset and stale request rejection',None)]],laws=LAWS,source_associations=ASSOCIATIONS,widgets=WIDGETS,event_kinds=EVENTS,fixture_frames=frames(),fixture_sequences=sequences(),discovery_candidates=CANDIDATES,guards=GUARDS)
D['descriptor_revision']='sha256:'+hashlib.sha256(json.dumps(D,sort_keys=True,ensure_ascii=False).encode()).hexdigest()
assert len(byid)==len(N) and len({e['id'] for e in E})==len(E)
assert all(n['parent_id'] is None or n['parent_id'] in byid for n in N)
assert all(e['from']['node'] in byid and e['to']['node'] in byid for e in E)
OUT.write_text(json.dumps(D,indent=2,ensure_ascii=False)+'\n')
print(f'Atlas: {len(N)} nodes, {len(E)} edges, {len(S)} source excerpts, {len(P)} file mappings')
