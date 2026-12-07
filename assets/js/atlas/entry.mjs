import { patchAtlas } from "./dom.mjs";
// Curated atlas renderer, shared by local LiveView and direct-file preview.
// Every observation is rendered from the selected frame; no simulated live mutations.
const esc = value => String(value ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const enc = value => encodeURIComponent(value ?? '');
const text = v => v == null ? 'Unavailable' : typeof v === 'object' ? JSON.stringify(v) : String(v);
const fmt = n => Number.isFinite(n) ? n.toLocaleString() : 'Unavailable';
const title = s => String(s ?? '').replaceAll('_',' ').replaceAll('-',' ');
const lenses = ['architecture','supervision','communication','resources','authority','source','failure'];
const lensKinds = {architecture:null,supervision:['supervises','contains'],communication:['calls','messages','writes','publishes','reads'],resources:['supervises','calls','contains'],authority:['authority','writes','same_physical','calls'],source:['implements','realizes','related','contains'],failure:['supervises','messages','writes','calls']};
const escapeJSON = v => esc(JSON.stringify(v,null,2));
const fields = v => v && typeof v === 'object' && Object.keys(v).length ? `<dl class="atlas-fields">${Object.entries(v).map(([k,val])=>`<dt>${esc(title(k))}</dt><dd>${typeof val==='object'&&val!==null?`<pre>${escapeJSON(val)}</pre>`:esc(text(val))}</dd>`).join('')}</dl>` : '<p class="atlas-muted">No safe state values available.</p>';
const badge = (label, tone='neutral') => `<span class="atlas-badge atlas-${tone}">${esc(label)}</span>`;
const btn = (label, action, id='', attrs='') => `<button type="button" data-action="${esc(action)}" data-id="${esc(id)}" ${attrs}>${esc(label)}</button>`;
const section = (heading, body, id='') => `<section class="atlas-panel" ${id?`id="${esc(id)}"`:''}><h2>${esc(heading)}</h2>${body}</section>`;

export function routeURL(d, ctx, id, changes = {}) {
  const node = d.nodes.find(n=>n.id===id);
  let path = id==='app'?'/':id==='sources'?'/atlas/sources':id==='coverage'?'/atlas/coverage':id==='templates'?'/atlas/templates':id.startsWith('source:')?`/atlas/sources/${enc(id.slice(7))}`:node?.parent_id==='app'?`/atlas/${enc(id)}`:node?`/atlas/${enc(node.subsystem_id)}/${enc(id)}`:'/atlas';
  const c={...ctx,...changes}; const q=new URLSearchParams();
  if(c.mode&&c.mode!=='live') q.set('mode',c.mode);
  if(c.lens&&c.lens!=='architecture') q.set('lens',c.lens);
  if(c.mode==='replay') for(const k of ['run','epoch','pos']) if(c[k]!=null)q.set(k,c[k]);
  if(c.mode==='fixture') for(const k of ['fixture','fixture_pos']) if(c[k]!=null)q.set(k,c[k]);
  if(c.focus)q.set('focus',c.focus);
  if(c.inc)q.set('inc',c.inc);
  return path+(q.size?'?'+q:'');
}

export function sourceLocation(s, metadata) {
  const status=metadata?.files?.[s.path]||'unavailable';
  const repo=metadata?.repository;
  const rev=metadata?.revision;
  // Defense in depth: links are commit-pinned HTTPS GitHub locations only.
  const safeRepo=typeof repo==='string'&&/^https:\/\/github\.com\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repo)&&!repo.split('/').slice(-2).some(part=>part==='.'||part==='..');
  const safeRev=typeof rev==='string'&&/^[0-9a-f]{40}([0-9a-f]{24})?$/.test(rev);
  return {status, url:status==='committed'&&safeRepo&&safeRev?`${repo}/blob/${rev}/${s.path.split('/').map(enc).join('/')}#L${s.start}${s.end===s.start?'':`-L${s.end}`}`:null};
}

export function mountAtlas(root, dispatch, offline=false, patchNavigation=null) {
  let data=null, query='', selected=null, zoom=1, listOnly=false, fresh=!offline, notice='', pending=false, formName='', draft={}, draftConfirmed=false, draftScope=null;
  let graphScroll={left:0,top:0}, dragging=false, dragCapture=null, eventPage=null, eventFilter='', fixturePos=null, diffPrevious={}, pageToken=0;
  const cameras=new Map(), retiredStreams=new Set();
  let navigation=null, focusBeforeSpotlight=null, selectedRow=null, timelineSort='position', timelineScale='position', laneFilter='', searchIndex=-1, clipboardNotice='';
  let timelineOrigin='auto', fixtureName='lost-reply', sourceReturn=null, writtenHash=null, restoringCamera=false, preparation=null;
  const reviewNotes=new Map();let reviewStatus='';
  const fixtureFrames=()=>fixtureName==='lost-reply'?descriptor().fixture_frames:descriptor().fixture_sequences?.find(x=>x.id===fixtureName)?.frames||[];
  const contextKey=c=>JSON.stringify([c?.route,c?.mode,c?.run??null,c?.epoch??null,c?.pos??null,c?.lens,c?.fixture??null,c?.fixture_pos??null,c?.focus??null,c?.inc??null]);
  const scopeKey=f=>JSON.stringify([f?.context?.vm_id,f?.context?.run_id,f?.context?.journal_epoch]);
  const currentCapture=()=>dragCapture||safeFrame().capture;
  const focusValue=()=>{
    if(!selected)return null;
    if(nodeBy(selected))return `node:${selected}`;
    if(descriptor().edges.some(e=>e.id===selected))return `edge:${selected}`;
    if(descriptor().laws?.some(l=>l.id===selected))return `law:${selected}`;
    if(sourceBy(selected))return `source:${selected}`;
    if(descriptor().guards?.some(g=>g.id===selected))return `guard:${selected}`;
    if(descriptor().discovery_candidates?.some(c=>c.id===selected))return `candidate:${selected}`;
    if(/^(law|guard|candidate|widget|instance|metric|command|command-result|sample|baseline|event-kind|phase|record|port|resource|field):/.test(selected))return selected;
    return `event:${selected}`;
  };
  const decodeFocus=v=>typeof v==='string'?v.replace(/^(edge|event|node|source):/,''):null;
  function evidenceEvents(){return [...new Map([...(safeFrame().edge_activity||[]),...currentEvents(),...(safeFrame().legacy_events||[])].map(e=>[e.event_id,e])).values()];}
  function activeEdge(){const d=descriptor();return d.edges.find(e=>e.id===selected)||d.edges.find(e=>e.id===evidenceEvents().find(r=>r.event_id===selected)?.edge_id);}
  function selectEvidence(id){
    if(activeEdge()?.id!==id&&descriptor().edges.some(e=>e.id===id))focusBeforeSpotlight=selected;
    selected=id;selectedRow=/^record:(permit|job|scope|message):/.test(id)?id.slice(7):null;render();rememberCamera();
    const pin=id.startsWith('instance:')?id.slice(9):context().inc;
    if(offline)nav(context().route,{focus:focusValue(),inc:pin},{replace:true});
    else if(patchNavigation)nav(context().route,{focus:focusValue(),inc:pin},{replace:true});
  }
  function copy(value){
    if(!value){clipboardNotice='No verified permalink available.';render();return;}
    if(!navigator.clipboard?.writeText){clipboardNotice='Clipboard unavailable; select and copy the displayed value.';render();return;}
    navigator.clipboard.writeText(value).then(()=>{clipboardNotice='Copied.';render();},()=>{clipboardNotice='Clipboard unavailable; select and copy the displayed value.';render();});
  }

  let commandToken=0, awaitingSample=null, playback=null, playTimer=null, collapsedEdges=[];
  const readiness=f=>f.instances?.['lab.controller']?.state?.readiness;
  function sampleReady(f, wait) {
    if(!wait||!f.context||f.mode!=='live')return false;
    if(f.context.vm_id!==wait.vm)return true;
    if(wait.run!==undefined && (f.context.run_id??null)!==wait.run)return false;
    if(wait.readiness && readiness(f)!==wait.readiness)return false;
    return f.frame_id!==wait.frame && (!wait.at||f.assembled_at_ms>=wait.at);
  }
  function pausePlayback(){clearTimeout(playTimer);playTimer=null;playback=null;}
  function schedulePlayback(){
    clearTimeout(playTimer);playTimer=null;
    if(!playback||navigation||dragging)return;
    playTimer=setTimeout(playStep,650);
  }
  function playStep(){
    playTimer=null;
    if(!playback||navigation)return;
    const f=safeFrame(),c=f.capture,pos=f.cursor?.pos??c?.head;
    if(!c||c.run_id!==playback.run||c.epoch!==playback.epoch||pos>=playback.head){pausePlayback();render();return;}
    seek(pos+1,true);
    if(context().mode==='fixture')schedulePlayback();
  }
  function togglePlayback(){
    if(playback){pausePlayback();render();return;}
    const f=safeFrame(),c=f.capture;
    if(!c||navigation||(!offline&&!fresh)||!['live','replay','fixture'].includes(context().mode))return;
    if(context().mode==='fixture'&&fixturePos===null)return;
    playback={run:c.run_id,epoch:c.epoch,head:c.head};
    const pos=f.cursor?.pos??c.head;
    if(pos>=c.head||context().mode==='live')seek(0,true);
    render();schedulePlayback();
  }
  const safeFrame=()=>{if(data?.context.mode==='fixture'&&fixturePos!==null){const frame=fixtureFrames()[fixturePos];if(frame)return frame;}return data?.frame||{instances:{},events:[],metrics:[],quality:{status:'Waiting for a sample'}};};
  const descriptor=()=>data.descriptor;
  const context=()=>data.context;
  const nodeBy=id=>descriptor().nodes.find(n=>n.id===id);
  const sourceBy=id=>descriptor().sources.find(s=>s.id===id);
  const inst=n=>{
    const i=n?.physical_id?safeFrame().instances?.[n.physical_id]:null;
    const pinned=context().inc,route=nodeBy(context().route);
    // Do not substitute the replacement when the route's physical owner is pinned.
    if(pinned&&n?.physical_id&&route?.physical_id===n.physical_id&&i?.incarnation_id!==pinned){
      const f=safeFrame(),identity=[...Object.values(f.instances||{}),...(f.retired_instances||[]),...(f.incarnation_positions||[]),...(f.lifecycle||[])].find(x=>x.incarnation_id===pinned);
      if(!identity||identity.physical_id===n.physical_id||identity.role===n.physical_id)return null;
    }
    return i;
  };
  const href=(id,changes={})=>offline?offlineHash({...context(),route:id,focus:id===context().route?focusValue():null,...changes}):routeURL(descriptor(),context(),id,{focus:id===context().route?focusValue():null,inc:id===context().route?context().inc:null,...changes});
  const link=(id,label,attrs='')=>`<a data-nav="${esc(id)}" href="${esc(href(id))}" ${attrs}>${esc(label)}</a>`;
  const nodeLabel=n=>n.runtime_kind==='none'?'Code / declared':n.runtime_kind==='aggregate'?(inst(n)?.state?'Aggregate sampled':'Aggregate unavailable'):inst(n)?.runtime_status==='running'?'Process present':inst(n)?.runtime_status==='suspended'?'Suspended':'Unavailable';
  function sourceCard(s, full=true) {
    if(!s)return '<p class="atlas-muted">No source anchor mapped.</p>';
    const location=sourceLocation(s,data.source);
    return `<article class="atlas-source"><div class="atlas-row">${badge(location.status)}${link('source:'+s.id,`${s.path}:${s.start}–${s.end}`)}</div><p class="atlas-muted">${esc(s.symbol)} · SHA-256 ${esc(s.sha256.slice(0,16))}…</p>${full?`<pre class="atlas-code">${s.excerpt.split('\n').map((l,i)=>`<span><i>${s.start+i}</i>${esc(l)}</span>`).join('')}</pre>`:''}${location.url?`<a class="atlas-external" href="${esc(location.url)}" target="_blank" rel="noopener noreferrer">Open exact GitHub lines ↗</a> ${btn('Copy permalink','copy-source',s.id)}<small> Local commit verified; remote publication not checked.</small>`:'<p class="atlas-muted">No verified remote link. Exact bundled excerpt; local changes may require regeneration.</p>'}</article>`;
  }
  function nodeSources(n, limit=6) {
    const refs=n?.source_refs||[];
    const byFile=[]; const seen=new Set();
    for(const id of refs){const s=sourceBy(id);if(s&&!seen.has(s.path)){byFile.push(s);seen.add(s.path);}}
    return byFile.slice(0,limit).map(s=>sourceCard(s,false)).join('')+(byFile.length>limit?`<p>${link('sources',`Browse all ${refs.length} source excerpts`)}</p>`:'')||'<p class="atlas-muted">No direct anchor; see related roles.</p>';
  }
  function path(n){const parents=[];let cur=n;while(cur){parents.unshift(cur);cur=nodeBy(cur.parent_id);}return parents;}
  function allChildren(id){return descriptor().nodes.filter(n=>n.parent_id===id);}
  function visibleNodes(route){
    const n=nodeBy(route),edge=activeEdge();if(!n)return [];
    if(n.id==='app')return allChildren(n.id);
    const direct=n.parent_id==='app'?allChildren(n.id):[n];
    const ids=new Set(direct.map(x=>x.id));
    const neighbors=n.parent_id==='app'?[]:descriptor().edges.filter(e=>e.from.node===n.id||e.to.node===n.id).flatMap(e=>[e.from.node,e.to.node]);
    // A selected cross-boundary endpoint must be visible even outside the circuit.
    const extra=[edge?.from.node,edge?.to.node,...neighbors].filter(id=>id&&!ids.has(id));
    return [...direct,...[...new Set(extra)].slice(0,Math.max(2,15-direct.length)).map(nodeBy).filter(Boolean)];
  }
  function graph(route){
    const nodes=visibleNodes(route);const isGroup=nodeBy(route)?.parent_id===null||nodeBy(route)?.parent_id==='app';
    const declared=nodes.filter(n=>isGroup&&n.parent_id===route&&n.layout);
    const baseY=Math.max(0,...declared.map(n=>n.layout.y+n.layout.h))+30;
    const layout=new Map(nodes.map((n,i)=>{const j=i-declared.length;return [n.id,declared.includes(n)?n.layout:{x:20+((isGroup?j:i)%3)*260,y:(isGroup?baseY:30)+Math.floor((isGroup?j:i)/3)*110,w:230,h:82}];}));
    const mapRole=id=>{let n=nodeBy(id);while(n&&!layout.has(n.id)){n=nodeBy(n.parent_id);}return n?.id;};
    const kinds=lensKinds[context().lens]||null;
    const candidates=descriptor().edges.filter(e=>!kinds||kinds.includes(e.kind)||e.id===activeEdge()?.id);
    const edges=[];const groups=new Map();
    for(const e of candidates){const a=mapRole(e.from.node),b=mapRole(e.to.node);if(!a||!b||a===b)continue;const key=a===e.from.node&&b===e.to.node?e.id:`${a}:${b}:${e.kind}`;if(groups.has(key)){groups.get(key).members.push(e.id);continue;}const row={...e,a,b,members:[e.id]};groups.set(key,row);edges.push(row);}
    collapsedEdges=edges;
    const width=810,height=Math.max(180,...[...layout.values()].map(b=>b.y+b.h+30));
    const recent=(safeFrame().edge_activity||safeFrame().events||[]);const spotlight=activeEdge();const paths=edges.map((e,i)=>{const a=layout.get(e.a),b=layout.get(e.b),ax=a.x+a.w/2,bx=b.x+b.w/2,ay=a.y+a.h,by=b.y;const gap=(ay+by)/2+(i%3-1)*4;const activity=recent.filter(r=>e.members.includes(r.edge_id));const last=activity.at(-1);return `<g class="atlas-edge atlas-edge-${esc(e.kind)} ${recent.some(r=>e.members.includes(r.edge_id))?'atlas-edge-observed':''} ${e.members.includes(spotlight?.id)?'atlas-edge-selected':''} ${spotlight&&!e.members.includes(spotlight.id)?'atlas-dim':''}" data-action="edge" data-id="${esc(e.id)}" tabindex="0" role="button" aria-label="${esc(e.label)}${e.members.length>1?` (${e.members.length} boundaries)`:``}"><title>${esc(e.label)} · ${esc(e.from.port)} → ${esc(e.to.port)} · ${e.members.length} declared boundaries · ${activity.length} retained activity records${last?' · '+esc(last.kind):''}</title><path d="M${ax} ${ay} V${gap} H${bx} V${by}" marker-end="url(#atlas-arrow)"/>${last?`<circle class="atlas-port-activity" cx="${bx}" cy="${by}" r="4"><title>${esc(last.kind)} · ${esc(last.event_id)}</title></circle>`:``}<path class="atlas-edge-hit" d="M${ax} ${ay} V${gap} H${bx} V${by}"/></g>`;}).join('');
    const tiles=nodes.map(n=>{const b=layout.get(n.id),i=inst(n),s=i?.state;const aggregate=safeFrame().aggregates?.groups?.[n.id];const desc=n.kind==='subsystem'?(aggregate?`${aggregate.mapped_processes} mapped processes`:`${allChildren(n.id).length} declared roles`):nodeLabel(n);return `<g class="atlas-node ${selected===n.id?'atlas-selected':''} ${spotlight&&![mapRole(spotlight.from.node),mapRole(spotlight.to.node)].includes(n.id)?'atlas-dim':''}" transform="translate(${b.x} ${b.y})" tabindex="0" role="button" data-action="select" data-id="${esc(n.id)}" aria-pressed="${selected===n.id}" aria-label="Select ${esc(n.title)}, ${esc(desc)}"><title>${esc(n.summary)}</title><rect width="${b.w}" height="${b.h}" rx="8"/><circle cx="14" cy="15" r="4" class="${i?.runtime_status==='running'?'atlas-live-dot':''}"/><text x="26" y="19" class="atlas-node-caption">${esc(desc.toUpperCase().slice(0,32))}</text><text x="14" y="42" class="atlas-node-title">${esc(n.title.slice(0,31))}</text><text x="14" y="62" class="atlas-node-caption">${esc(tileCaption(n,i,s))}</text></g>`;}).join('');
    const list=nodes.map(n=>`<li>${link(n.id,n.title)} <small>${esc(nodeLabel(n))}</small></li>`).join('');
    const nav=`<div class="atlas-row atlas-toolbar"><label>Lens <select id="atlas-lens">${lenses.map(l=>`<option ${l===context().lens?'selected':''}>${l}</option>`).join('')}</select></label>${btn('−','zoom','out')}${btn('+','zoom','in')}${btn('Fit','zoom','fit')}${btn('Center selected','center')}${nodeBy(selected)&&selected!==route?btn('Open selected','open-selected',selected):''}${nodeBy(route)?.parent_id?btn('Up','up'):''}${spotlight?btn('Exit spotlight','clear-spotlight'):''}${btn(listOnly?'Show graph':'List view','list')}${badge('Declared topology')}${descriptor().atomic_groups.filter(g=>g.members.some(id=>layout.has(id))).map(g=>`<span class="atlas-alias">${esc(g.members.map(id=>nodeBy(id)?.title).join(' / '))} · one physical owner</span>`).join('')}</div>`;
    const lensHelp={architecture:'Declared topology; highlighted boundaries have matching retained activity.',supervision:'Supervisor and containment relationships; presence is a point observation.',communication:'Declared calls and envelopes; highlights are retained records, not inferred delivery.',resources:'Same-incarnation measured resources; aliases share a physical owner.',authority:'Authority, permits and effect owners; state is scoped to the selected cursor.',source:'Declared implementation and realization links, not runtime proof.',failure:'Possible dependency paths; actual failures require a retained event or lifecycle observation.'};
    return nav+`<p class="atlas-muted atlas-lens-explanation">${esc(lensHelp[context().lens]||lensHelp.architecture)}</p>`+(listOnly?'':`<div class="atlas-graph-scroll" id="atlas-graph-scroll"><svg viewBox="0 0 ${width} ${height}" style="width:${zoom*100}%;min-width:${Math.round(650*zoom)}px" role="group" aria-label="Curated ${esc(route)} graph"><defs><marker id="atlas-arrow" markerWidth="6" markerHeight="6" refX="5" refY="3" orient="auto"><path d="M0 0 L6 3 L0 6" fill="currentColor"/></marker></defs>${paths}${tiles}</svg></div>`)+`<details class="atlas-list" ${listOnly?'open':''}><summary>Graph alternative (${nodes.length})</summary><ul>${list}</ul><h3>Visible boundaries</h3><ul>${edges.map(e=>`<li>${btn(e.label,'edge',e.id)} ${esc(e.from.port)} → ${esc(e.to.port)}</li>`).join('')}</ul></details>`;
  }
  function ports(n){
    if(!n?.ports?.length)return '<p>No declared ports.</p>';
    const d=descriptor();
    return `<ul class="atlas-relationships">${n.ports.map(port=>{
      const edges=d.edges.filter(e=>[e.from,e.to].some(p=>p.node===n.id&&p.port===port));
      return `<li>${btn(port,'reference','port:'+n.id+':'+port)} <small>${edges.length} declared ${edges.length===1?'boundary':'boundaries'}</small></li>`;
    }).join('')}</ul>`;
  }
  function tileCaption(n,i,s){
    if(context().lens==='resources')return i?.metrics?.memory!=null?`${fmt(i.metrics.memory)} B · ${fmt(i.metrics.message_queue_len)} msg`:'No metric sample';
    if(context().lens==='authority'&&s)return s.phase?`phase: ${s.phase}`:s.commit_count!=null?`effects ${s.commit_count} · v${s.record_version}`:s.held_count!=null?`held ${s.held_count} / ${s.capacity}`:'No authority field';
    if(context().lens==='source')return `${n.source_refs.length} mapped excerpts`;
    if(context().lens==='supervision'||context().lens==='failure')return i?.incarnation_id?`inc ${i.incarnation_id.slice(0,9)} · ${i.runtime_status}`:'No observed incarnation';
    if(context().lens==='communication')return `${(safeFrame().edge_activity||[]).filter(e=>descriptor().edges.some(x=>x.id===e.edge_id&&(x.from.node===n.id||x.to.node===n.id))).length} retained activity records`;
    return s?.phase?`phase: ${s.phase}`:i?.incarnation_id?`inc ${i.incarnation_id.slice(0,9)}`:n.id;
  }
  function ageLabel(i){
    if(!i?.sample_at_ms)return 'No point-sample timestamp';
    if(safeFrame().mode!=='live')return `Retained sample ${new Date(i.sample_at_ms).toISOString()}`;
    const age=Math.max(0,(safeFrame().assembled_at_ms??i.sample_at_ms)-i.sample_at_ms);
    return `${age} ms old at frame assembly${age>2000?' · stale':''}`;
  }
  function tree(){return `<nav aria-label="Atlas navigation"><div class="atlas-nav-group">${link('app','System overview',context().route==='app'?'aria-current="page"':'')}${allChildren('app').map(n=>`<div>${link(n.id,n.title,context().route===n.id?'aria-current="page"':'')}${context().route===n.id||nodeBy(context().route)?.parent_id===n.id?`<ul>${allChildren(n.id).map(c=>`<li>${link(c.id,c.title,context().route===c.id?'aria-current="page"':'')}</li>`).join('')}</ul>`:''}</div>`).join('')}${link('sources','Source index')}${link('coverage','Coverage')}</div><a class="atlas-workbench-link" href="${offline?'index.html':'/mechanisms/admission'}">Original workbench ↗</a></nav>`;}
  function search(){if(!query.trim())return '';const q=query.trim().toLowerCase();const nodes=descriptor().nodes.filter(n=>[n.id,n.title,n.summary].some(s=>s.toLowerCase().includes(q))).slice(0,12);const sources=descriptor().sources.filter(s=>(s.path+' '+s.symbol).toLowerCase().includes(q)).slice(0,12);const edges=descriptor().edges.filter(e=>(e.label+' '+e.id).toLowerCase().includes(q)).slice(0,8);return `<div class="atlas-search-results"><strong>Navigation matches</strong>${nodes.map(n=>link(n.id,n.title)).join('')}${sources.map(s=>link('source:'+s.id,`${s.path}:${s.start} ${s.symbol}`)).join('')}${edges.map(e=>btn(e.label,'edge',e.id)).join('')}${!nodes.length&&!sources.length&&!edges.length?'<p>No matches</p>':''}</div>`;}
  function metricValues(n){const f=safeFrame(),i=inst(n);return n?.id==='app'?(f.aggregates?.vm?{...f.aggregates.vm,mapped_processes:f.aggregates.mapped?.mapped_processes,unavailable_roles:f.aggregates.mapped?.unavailable_roles}:null):(f.aggregates?.groups?.[n?.id]||i?.metrics);}
  function metricStrip(n){const values=metricValues(n);return `<div class="atlas-metrics">${values?Object.entries(values).map(([key,v])=>`<div><small>${btn(title(key),'reference','resource:'+n.id+':'+key)}</small><strong>${esc(fmt(v))}</strong><span>${key.includes('memory')?'bytes':key.includes('queue')?'messages':key==='reductions'?'reductions':'count'}</span></div>`).join(''):'<p class="atlas-muted">No measured metrics at this cursor.</p>'}</div>`;}
  function history(n,i=inst(n)){const rows=(safeFrame().metrics||[]).filter(m=>m.physical_instance_id===(i?.physical_instance_id||n.physical_id)&&m.incarnation_id===i?.incarnation_id);return rows.length?rows.map(m=>{const samples=m.samples.filter(s=>Number.isFinite(s.value));const min=Math.min(...samples.map(s=>s.value)),max=Math.max(...samples.map(s=>s.value));const start=samples[0]?.timestamp_ms??0,end=samples.at(-1)?.timestamp_ms??start;const segments=[];let previous=null;for(const sample of samples){if(!previous||sample.timestamp_ms-previous.timestamp_ms>2500||sample.timestamp_ms<=previous.timestamp_ms)segments.push([]);segments.at(-1).push(`${(sample.timestamp_ms-start)*280/Math.max(end-start,1)},${48-(sample.value-min)*44/Math.max(max-min,1)}`);previous=sample;}const tail=samples.slice(-2),dt=tail.length===2?tail[1].timestamp_ms-tail[0].timestamp_ms:0;const rate=m.metric_id==='reductions'&&dt>0&&dt<=2500&&tail[1].value>=tail[0].value?(tail[1].value-tail[0].value)*1000/dt:null;return `<article class="atlas-metric"><strong>${esc(title(m.metric_id))}</strong><small> ${esc(m.unit)} · ${samples.length} point samples</small><svg viewBox="0 0 280 52" role="img" aria-label="${esc(m.metric_id)} sample history">${segments.map(points=>points.length===1?`<circle cx="${points[0].split(',')[0]}" cy="${points[0].split(',')[1]}" r="2" fill="currentColor"/>`:`<polyline points="${points.join(' ')}" fill="none" stroke="currentColor" stroke-width="1.5"/>`).join('')}</svg><span>${esc(fmt(samples.at(-1)?.value))}${rate!==null?` · ${esc(fmt(Math.round(rate)))} reductions/s`:``}</span><small>Breaks indicate observation gaps over 2.5 s.</small><details><summary>Point samples</summary><ul>${samples.slice().reverse().map(s=>`<li>${btn(new Date(s.timestamp_ms).toISOString()+' · '+s.value+' '+m.unit,'reference','metric:'+m.metric_id+':'+s.sample_id)} <small>${esc(s.quality||'unavailable')}${s.position!=null?' · position '+s.position:''}</small></li>`).join('')}</ul></details></article>`;}).join(''):'<p class="atlas-muted">No comparable same-incarnation samples.</p>';}
  function relationships(n){const edges=descriptor().edges.filter(e=>e.from.node===n.id||e.to.node===n.id).filter(e=>e.kind!=='contains');return edges.map(e=>`<li>${btn(e.label,'edge',e.id)} <span class="atlas-muted">${esc(e.kind)}</span> ${focusLink(e.from.node===n.id?e.to.node:e.from.node,nodeBy(e.from.node===n.id?e.to.node:e.from.node)?.title||'Neighbor','edge:'+e.id)}</li>`).join('')||'<li>No declared lateral relationships.</li>';}
  function table(headers, rows, name='', rowKeys=null) {
    return rows.length?`<div class="atlas-table-wrap"><table ${name?`aria-label="${esc(name)}"`:''}><thead><tr>${headers.map(h=>`<th scope="col">${esc(h)}</th>`).join('')}</tr></thead><tbody>${rows.map((row,j)=>`<tr>${row.map((v,k)=>`<td>${k===0&&rowKeys?btn(text(v),'record',rowKeys[j]):esc(text(v))}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`:'<p class="atlas-muted">No entries in the selected observation.</p>';
  }
  function sourceRefs(refs=[]) {
    const unique=[...new Set(refs)];
    return unique.slice(0,6).map(id=>sourceCard(sourceBy(id),false)).join('')+(unique.length>6?`<details><summary>${unique.length-6} more exact anchors</summary>${unique.slice(6).map(id=>sourceCard(sourceBy(id),false)).join('')}</details>`:'');
  }
  function widgetSource(id) {const w=descriptor().widgets?.find(w=>w.id===id);return w?.source_refs?.length?`<details><summary>${esc(id)} · renderer source</summary>${sourceRefs(w.source_refs)}</details>`:'';}
  function lawPanel() {
    const f=safeFrame(), laws=f.laws||[],subject=nodeBy(context().route)?.physical_id;
    return section('Scoped laws / guard evidence',laws.length?laws.map(l=>{const d=descriptor().laws?.find(x=>x.id===l.law_id);return `<article class="atlas-law"><h3>${btn(l.law_id,'reference','law:'+l.law_id)} · ${esc(l.label||d?.title)}</h3>${badge(l.status,l.status==='violated'?'warn':l.status==='passed'?'live':'neutral')}<p>${esc(l.explanation)}</p><p class="atlas-muted">${esc(l.subjects?.join(' / ')||'Run-wide retained scope')}${subject&&l.subjects&&!l.subjects.includes(subject)?' · Different subject; run-wide result, not a verdict for this role':''}</p><small>${esc(l.method)} · ${esc(text(l.scope))}</small><details><summary>Assumptions and evidence references</summary><ul>${(l.assumptions||[]).map(a=>`<li>${esc(a)}</li>`).join('')}</ul>${(l.evidence_refs||[]).map(ref=>btn(ref,'event',ref)).join('')||'<p>No matching evidence.</p>'}${sourceRefs(d?.source_refs)}</details></article>`;}).join(''):'<p class="atlas-muted">No evaluated laws in declared or unavailable data. Model and illustrative fixtures are not live verdicts.</p>','atlas-laws');
  }
  function candidateReview(){return section('AST candidate review',`<p>Retained parser results are hypotheses, not observed mechanisms. Changed source bytes disable exact evidence links. Reviews remain local to this LiveView session; no promotion.</p>${reviewStatus?`<p role="status">${esc(reviewStatus)}</p>`:''}${[...(descriptor().discovery_candidates||[])].sort((a,b)=>Number(selected==='candidate:'+b.id)-Number(selected==='candidate:'+a.id)).map(c=>{const review=data.reviews?.[c.id],allowed=!offline&&fresh&&context().mode==='live'&&c.source_status==='matching bytes'&&data.source?.files?.[c.path]==='committed';return `<article class="atlas-source"><h3>${esc(c.mechanism)} · ${esc(c.symbol)}</h3>${selected==='candidate:'+c.id?badge('Selected candidate'):''}${badge(c.source_status,c.source_status==='matching bytes'?'neutral':'warn')}<p>${esc(c.path)}:${c.start}–${c.end} · ${esc(c.parser)} · ${esc(c.revision)}</p>${fields({status:c.status,score:c.score,matched:c.matched,missing:c.missing,contradictions:c.contradictions,unresolved:c.unresolved})}${nodeBy('template.'+c.mechanism)?link('template.'+c.mechanism,'Review declared mechanism'):''}${sourceRefs(c.source_refs)}${review?fields(review):''}${allowed?`<label>Session-local review note <textarea data-review-note="${esc(c.id)}" maxlength="512">${esc(reviewNotes.get(c.id)??review?.note??'')}</textarea></label><div class="atlas-row">${['accepted','refined','rejected'].map(decision=>btn(title(decision),'review-candidate',c.id+'|'+decision)).join('')}</div>`:'<p>Review disabled: requires live session and matching committed source.</p>'}</article>`;}).join('')}`,'atlas-candidates');}
  function instanceRows(n){
    const f=safeFrame(),role=n.physical_id||n.id;
    const childIds=new Set((inst(n)?.state?.children||[]).map(c=>c.incarnation_id).filter(Boolean));
    const rows=Object.values(f.instances||{}).filter(i=>i.incarnation_id&&(i.logical_parents?.includes(role)||childIds.has(i.incarnation_id)));
    const old=(f.retired_instances||[]).filter(i=>i.logical_parents?.includes(role)||i.physical_id===role);
    const lifecycle=(f.lifecycle||[]).filter(i=>i.role===role||childIds.has(i.incarnation_id));
    if(!rows.length&&!old.length&&!lifecycle.length&&!['web.session','runtime.tasks','app','lab.run','lab.runs'].includes(role))return '';
    return section('Physical owner drill / lifecycle',`<p>Each opaque incarnation denotes one sampled process. Prior identities are not replaced by a current owner. Bounded results are not a VM-wide census.</p>${table(['Incarnation','Role / aliases','Status','Sample quality'],rows.map(i=>[i.incarnation_id,(i.logical_parents||[i.physical_id]).join(' / '),i.runtime_status,i.quality?.status]),'Physical instances',rows.map(i=>'instance:'+i.incarnation_id))}${old.length?`<h3>Earlier live samples</h3>${table(['Incarnation','Status'],old.map(i=>[i.incarnation_id,i.status]),'Earlier sampled identities',old.map(i=>'instance:'+i.incarnation_id))}`:''}${lifecycle.length?`<h3>Retained lifecycle</h3>${table(['Incarnation','Position','Report'],lifecycle.map(i=>[i.incarnation_id,i.position,i.status]),'Retained lifecycle reports',lifecycle.map(i=>'instance:'+i.incarnation_id))}`:''}${widgetSource('UI44')}`,'atlas-instance-drill');
  }
  function instanceInspector(id){
    const f=safeFrame(),inc=id.slice(9),i=Object.values(f.instances||{}).find(x=>x.incarnation_id===inc),old=(f.retired_instances||[]).find(x=>x.incarnation_id===inc),life=(f.lifecycle||[]).filter(x=>x.incarnation_id===inc);
    const retained=(f.incarnation_positions||[]).find(x=>x.incarnation_id===inc);
    const parents=i?.logical_parents||old?.logical_parents||[i?.physical_id||old?.physical_id||retained?.role||life[0]?.role].filter(Boolean);
    return section('Physical incarnation',`<p><code>${esc(inc)}</code></p>${parents.map(p=>nodeBy(p)?link(p,nodeBy(p).title):esc(p)).join(' · ')}${i?`<p>${badge(i.runtime_status)} ${badge(i.quality?.status)} ${esc(ageLabel(i))}</p>${fields(i.state)}${fields(i.metrics)}${history({physical_id:i.physical_id},i)}`:old?`<h3>Last bounded point observation (not current)</h3>${fields(old)}`:'<p>No point sample for this incarnation at this cursor. No replacement substituted.</p>'}${retained&&f.capture?`<p>${btn('Pin last retained owner position','seek',retained.position)}${retained.evidence_position!=null&&retained.evidence_position!==retained.position?btn('Pin last retained state','seek',retained.evidence_position):''}${retained.sample_position!=null?btn('Pin matching independent sample','seek',retained.sample_position):''}</p>`:''}${life.length?table(['Position','Lifecycle report','Evidence'],life.map(r=>[r.position,r.status,r.event_id||'Reset baseline']),'Lifecycle reports'):''}${life.filter(r=>r.event_id).map(r=>btn('Inspect '+r.status,'event',r.event_id)).join('')}<p>Read-only incarnation view. Commands target only current declared owners.</p>`,'atlas-inspector');
  }
  function metricInspector(id){
    const split=id.indexOf(':',7),metric=id.slice(7,split),sampleId=id.slice(split+1),f=safeFrame();
    for(const m of f.metrics||[]){const p=m.metric_id===metric&&m.samples.find(x=>x.sample_id===sampleId);if(p)return section('Selected metric point',fields({...p,metric:m.metric_id,unit:m.unit,physical_instance_id:m.physical_instance_id,incarnation_id:m.incarnation_id})+btn('Open owner incarnation','reference','instance:'+m.incarnation_id)+(p.position!=null?btn('Pin retained position','seek',p.position):'<p>Live point sample; no retained replay position asserted.</p>'),'atlas-inspector');}
    return section('Selected metric point','<p>This exact point is unavailable at this cursor. No newer value substituted.</p>','atlas-inspector');
  }
  function realizationPanel(n){
    const edges=descriptor().edges.filter(e=>['realizes','related'].includes(e.kind)&&e.to.node===n.id);
    if(n.kind!=='template')return '';
    return section('Realizations and associations',`<p>Declared links identify implementations or disposable examples, not proof of a running mechanism.</p>${edges.length?edges.map(e=>{const role=nodeBy(e.from.node);return `<article class="atlas-source"><h3>${link(role.id,role.title)}</h3>${badge(e.kind==='realizes'?'Declared runtime realization':'Code / disposable association')} ${badge(nodeLabel(role))}<p>${esc(role.summary)}</p>${btn('Inspect exact relationship','edge',e.id)}</article>`;}).join(''):'<p>No actual realization mapped; model only.</p>'}${n.template_metadata?fields(n.template_metadata):''}`,'atlas-realizations');
  }
  function recordFields(e){
    const request=e.fields?.request||e.fields?.grant||e.fields||{};
    return {message:e.message_id||e.fields?.message_id,attempt:e.attempt_id||request.attempt_id,scope:e.authority_scope||e.job_id||request.scope||request.job_id};
  }
  function recordLinks(row, kind){
    if(!row)return '';
    const request=row.request||row,attempt=request.attempt_id,owner=request.owner_incarnation;
    const f=safeFrame(),matches=evidenceEvents().filter(e=>{const r=recordFields(e);return row.message_id?r.message===row.message_id:attempt?r.attempt===attempt:request.scope||row.job_id?r.scope===(request.scope||row.job_id):false;});
    const scopes=[...new Set(matches.map(e=>recordFields(e).scope).filter(Boolean))];
    const scope=request.scope||row.job_id||(attempt&&scopes.length===1?scopes[0]:null);
    const identity=[...Object.values(f.instances||{}),...(f.incarnation_positions||[]),...(f.retired_instances||[])].find(i=>i.incarnation_id===owner);
    const role=identity?.physical_id||identity?.role;
    const worker=row.worker_id||(role?.startsWith('lab.worker-')?role.slice(-1):null);
    const scopeLink=scope?focusLink('lab.store','Open exact authority / effect record','record:scope:'+scope):'';
    const jobLink=scope?focusLink('lab.controller','Open job record','record:job:'+scope):'';
    return `<div class="atlas-row">${owner?btn('Inspect owner incarnation','reference','instance:'+owner):''}${worker?focusLink('lab.worker-'+worker,'Open worker',owner?'instance:'+owner:'node:lab.worker-'+worker):''}${kind!=='scope'?scopeLink:''}${kind!=='job'?jobLink:''}${attempt&&kind!=='permit'?focusLink('lab.pool','Open exact permit','record:permit:'+attempt):''}${request.scope&&row.message_id?focusLink('lab.channel','Open exact envelope','record:message:'+row.message_id):''}</div><h3>Matching retained identifiers</h3>${matches.map(e=>btn(`${e.kind} · ${e.capture_pos??e.seq}`,'event',e.event_id)).join('')||'<p>No matching identifiers in the retained page.</p>'}<p>Matching identifiers do not establish causal order without recorded parents.</p>`;
  }
  function recordFor(n,key){
    const [kind,...parts]=key.split(':'),id=parts.join(':'),s=inst(n)?.state;
    const row=kind==='permit'?s?.attempts?.find(a=>a.attempt_id===id):kind==='job'?Object.values(s?.jobs||{}).find(j=>j.job_id===id):kind==='scope'?Object.values(s?.records||{}).find(r=>r.scope===id):kind==='message'?[...(s?.pending||[]),...(s?.held||[])].find(e=>e.message_id===id):null;
    return {kind,id,row};
  }
  function preparationAllowed(){return !offline&&fresh&&!navigation&&!pending&&!awaitingSample&&context().mode==='live'&&!context().inc&&!selected?.startsWith('instance:');}
  function prepareButton(label,target,name,args){
    const allowed=preparationAllowed()&&!!inst(nodeBy(target))?.incarnation_id;
    return btn(label,'prepare-command',JSON.stringify({target,name,args}),allowed?'':'disabled title="Requires current live owner"');
  }
  function recordActions(n,key){
    const {kind,id,row}=recordFor(n,key),f=safeFrame();
    if(!row){const refs=evidenceEvents().filter(e=>{const r=recordFields(e);return kind==='permit'?r.attempt===id:kind==='message'?r.message===id:r.scope===id;});return `<p>Selected ${esc(kind)} is not present in this frame. No replacement substituted.</p>${refs.map(e=>btn(`${e.kind} · ${e.capture_pos??e.seq}`,'event',e.event_id)).join('')}`;}
    let actions='';
    if(kind==='job'||kind==='scope'){
      const job=kind==='job'?row.job_id:row.scope;
      for(const worker of ['a','b']){
        const role='lab.worker-'+worker,local=inst(nodeBy(role))?.state;
        if(['idle','done','rejected'].includes(local?.phase))actions+=prepareButton('Prepare authority transfer to '+worker.toUpperCase(),'lab.authority','transfer_authority',{job_id:job,worker_id:worker});
        if(local?.grant?.scope===job){
          if(local.phase==='admitted')actions+=prepareButton('Prepare dispatch on '+worker.toUpperCase(),role,'dispatch_granted',{job_id:job});
          if(local.phase==='unknown')actions+=prepareButton('Prepare reconciliation on '+worker.toUpperCase(),role,'reconcile',{job_id:job});
          if(['done','rejected'].includes(local.phase))actions+=prepareButton('Prepare authorized retry on '+worker.toUpperCase(),role,'retry_authorized',{job_id:job});
        }
      }
    }
    if(kind==='message'&&inst(n)?.state?.held?.some(e=>e.message_id===id))actions+=prepareButton('Prepare release of this held request','lab.channel','release_held_request',{message_id:id});
    const heading={permit:'Permit / owning attempt',job:'Job / attempt',scope:'Authority / effect record',message:'Channel envelope'}[kind]||'Record';
    return `<h3>${esc(heading)}</h3>${fields(row)}${recordLinks(row,kind)}${actions?`<h3>Contextual operations</h3><p>Prepare the existing typed form; nothing is executed by selecting a record. ${f.mode!=='live'||context().inc?'Historical and illustrative records are read only.':''}</p><div class="atlas-row">${actions}</div>`:''}${nodeSources(n,2)}`;
  }
  function prepareCommand(value){
    if(!preparationAllowed())return;
    let request;try{request=JSON.parse(value);}catch{return;}
    const {target,name,args}=request,n=nodeBy(target),c=descriptor().capabilities.find(x=>x.id===name&&x.targets.includes(target));
    if(!n||!c||!inst(n)?.incarnation_id)return;
    preparation={target,name,args,scope:scopeFor(safeFrame(),n,name,args.worker_id)};
    selectedRow=null;
    if(context().route===target){selected='command:'+name;applyPreparation();render();root.querySelector('#atlas-controls')?.scrollIntoView({block:'nearest'});}
    else nav(target,{focus:'command:'+name,inc:null});
  }
  function applyPreparation(){
    if(!preparation||context().route!==preparation.target)return;
    const {target,name,args,scope}=preparation;preparation=null;
    if(context().mode!=='live'||context().inc||scope!==scopeFor(safeFrame(),nodeBy(target),name,args.worker_id)){notice='Prepared record target changed; review current owner before acting.';return;}
    formName=name;draft={...args};draftConfirmed=false;draftScope=scope;
  }
  function roleWidgets(n) {
    const f=safeFrame(),i=inst(n),s=i?.state,owner=f.owner_reports?.[n.physical_id],independent=f.mode==='replay'?f.independent_samples?.[n.physical_id]:i;let body='';
    if(n.physical_id?.startsWith('lab.')) {
      body+=section('Belief and boundary evidence',`<div class="atlas-split"><div><h3>Selected owner report</h3><p>${esc(owner?.event_id||'Reset baseline or unavailable')}</p>${fields(owner?.state)}</div><div><h3>${f.mode==='live'?'Independent point sample':f.mode==='fixture'?'Illustrative state':'Retained independent sample at this position'}</h3><p>${esc(independent?.sample_at_ms?new Date(independent.sample_at_ms).toISOString():independent?.state_origin||'Unavailable')}</p>${fields(independent?.state)}</div></div><p>Separate observation times; a timeout does not establish absence of an effect. A reported result is not automatically worker knowledge.</p>${widgetSource('UI25')}`,'atlas-evidence');
    }
    if(n.id==='runtime.ledger'){
      const valid=Number.isInteger(s?.capacity)&&Array.isArray(s?.held);
      body+=section('Actual shared admission capacity',valid?`<p>${s.held.length} of ${s.capacity} held keys (one Ledger owner)</p>${table(['Held key'],s.held.map(k=>[k]))}<p>Read-only atlas. ${link('template.admission','Admission model and realization')} · <a href="${offline?'index.html':'/mechanisms/admission'}">Open original Pulse / Sample controls</a>.</p>${widgetSource('UI29')}`:'<p>Ledger unavailable; capacity and held count not inferred.</p>','atlas-ledger');
    }
    if(n.id==='lab.pool') {
      const held=s?.held_count,capacity=s?.capacity;
      body+=section('Permit ownership',Number.isInteger(held)&&Number.isInteger(capacity)?`<p>${held} of ${capacity} ${f.mode==='fixture'?'illustrative':'actual'} held permits</p><div class="atlas-permits">${Array.from({length:capacity},(_,j)=>`<span class="${j<held?'atlas-permit-held':''}">${j<held?'Held':'Free'}</span>`).join('')}</div>${table(['Attempt','Owner incarnation'],(s.attempts||[]).map(a=>[a.attempt_id,a.owner_incarnation]),'Actual held permits',(s.attempts||[]).map(a=>'permit:'+a.attempt_id))}${btn('Inspect capacity guard','reference','guard:pool-capacity')}${widgetSource('UI29')}`:'<p>Pool unavailable; no permit count inferred.</p>','atlas-permits');
    }
    if(n.id==='lab.controller') {
      body+=section('Jobs and attempts',table(['Job','Status','Worker','Attempt','Payload'],Object.values(s?.jobs||{}).map(j=>[j.job_id,j.status,j.worker_id,j.attempt_id,j.payload]),'Jobs',Object.values(s?.jobs||{}).map(j=>'job:'+j.job_id))+btn('Inspect queue guard','reference','guard:queue-capacity')+widgetSource('UI30'),'atlas-jobs');
      body+=section('Scenario and barrier inspector',`<p>Run one fixed script from a fresh reset. Cancel stops future steps; it does not roll back effects. At most 8 pending jobs and 32 total job records per run.</p>${table(['Scenario','Required profile'],(descriptor().scenarios||[]).map(x=>[`${x.id}: ${x.title}`,x.required_profile||'Either']),'Scenario choices',(descriptor().scenarios||[]).map(x=>'scenario:'+x.id))}${s?.script?`<h3>${esc(s.script.id)} · ${esc(s.script.status)}</h3><progress value="${esc(s.script.step)}" max="${esc(s.script.total)}"></progress><p>${esc(s.script.step)} / ${esc(s.script.total)} · Expected: ${esc(s.script.expected)}</p>${fields(s.script.observed)}${s.script.observed?btn('Inspect current barrier','reference','record:barrier:'+s.script.id):''}${s.script.reason?`<p>${esc(s.script.reason)}</p>`:''}${(s.script.observed?.evidence_refs||[]).map(ref=>btn(ref,'event',ref)).join('')}`:'<p>No active script in this frame.</p>'}${widgetSource('UI45')}`,'atlas-scenario');
    }
    if(n.physical_id==='lab.store') {
      const records=Object.values(s?.records||{});
      body+=section('Authority and effects',`<p>Write gate: ${esc(s?.write_gate||'Unavailable')} · record version ${esc(text(s?.record_version))} · commit counter ${esc(text(s?.commit_count))}</p>${table(['Scope','Epoch','Activated attempt','Activated owner','Effect result','Effect attempt'],records.map(r=>[r.scope,r.epoch,r.attempt_id,r.owner_incarnation,r.effect?.result,r.effect?.attempt_id]),'Authority and effect records',records.map(r=>'scope:'+r.scope))}<div class="atlas-row">${['activation-epoch','exact-authority','write-scope','matching-payload','effect-reuse'].map(g=>btn(title(g),'reference','guard:'+g)).join('')}</div>${widgetSource('UI31')}`,'atlas-authority');
    }
    if(n.id==='lab.channel') {
      const rows=[...(s?.pending||[]).map(e=>['Forwarded / pending',e]),...(s?.held||[]).map(e=>['Held',e])];
      body+=section('Envelopes and fault rules',table(['Message','State','Worker','Scope','Epoch','Attempt'],rows.map(([phase,e])=>[e.message_id,phase,e.worker_id,e.request?.scope,e.request?.epoch,e.request?.attempt_id]),'Envelope state',rows.map(([,e])=>'message:'+e.message_id))+fields(s?.rules)+`<p>Rule installed is not suppression. Actual applied faults appear on the timeline.</p><h3>Retained channel outcomes</h3>${currentEvents().filter(e=>e.role==='lab.channel'&&['message_dropped','reply_forwarded','outcome_unknown','request_forwarded','ingress_rejected','store_result_received','store_unknown_received','release_rejected'].includes(e.kind)).map(e=>`<p>${btn(`${e.capture_pos} · ${e.kind}`,'event',e.event_id)} ${e.message_id||e.fields?.message_id?btn(e.message_id||e.fields?.message_id,'record','message:'+(e.message_id||e.fields?.message_id)):''}</p>`).join('')}${widgetSource('UI32')}`,'atlas-envelopes');
    }
    if(n.id.startsWith('lab.worker-')) {
      const phases=['idle','admitted','running','unknown','done','rejected'];
      body+=section('Attempt state machine',`<p>Declared transitions: idle → admitted → running → done / rejected / unknown; unknown → matching reply or positive lookup → done / rejected.</p><div class="atlas-phase-list">${phases.map(phase=>btn(phase,'reference','phase:'+n.id+':'+phase,s?.phase===phase?'aria-current="step" class="atlas-phase-current"':'')).join('')}</div><p>${s?.phase?(f.mode==='fixture'?'Illustrative phase: ':'Observed phase: ')+esc(s.phase):'Phase unavailable; suspension is not a protocol phase.'}</p>${fields(s?.grant)}${fields(s?.result)}${s?.grant?`<div class="atlas-row">${focusLink('lab.store','Inspect matching authority scope','record:scope:'+s.grant.scope)}${focusLink('lab.pool','Inspect attempt permit','record:permit:'+s.grant.attempt_id)}${s.message_id?focusLink('lab.channel','Inspect matching envelope','record:message:'+s.message_id):''}${({admitted:'dispatch_granted',unknown:'reconcile',done:'retry_authorized',rejected:'retry_authorized'})[s.phase]?prepareButton('Prepare '+title(({admitted:'dispatch_granted',unknown:'reconcile',done:'retry_authorized',rejected:'retry_authorized'})[s.phase]),n.id,({admitted:'dispatch_granted',unknown:'reconcile',done:'retry_authorized',rejected:'retry_authorized'})[s.phase],{job_id:s.grant.scope}):''}</div>`:''}<p>Transition and guard implementation: ${['exact-authority','matching-reply'].filter(id=>descriptor().guards?.some(g=>g.id===id)).map(id=>btn(id,'reference','guard:'+id)).join('')}</p>${widgetSource('UI15')}`,'atlas-worker');
    }
    if(s?.children)body+=section('Actual supervisor children',table(['Child','Type','Status','Incarnation'],s.children.map(c=>[c.id,c.type,c.status,c.incarnation_id]),'Supervisor children',s.children.map(c=>'child:'+c.incarnation_id))+`<p>${s.omitted_count||0} omitted</p>`+widgetSource('UI38'));
    if(s?.entries)body+=section('Bounded registered instances',table(['Kind','Opaque ID','Incarnation'],s.entries.map(e=>[e.kind,e.id,e.incarnation_id]),'Registered instances',s.entries.map(e=>'instance:'+e.incarnation_id))+`<p>${s.omitted_count||0} omitted</p>`+widgetSource('UI44'));
    const prev=f.mode==='replay'?f.prior_owner_reports?.[n.physical_id]:diffPrevious[n.physical_id];
    if((f.mode==='live'||f.mode==='replay')&&prev?.incarnation_id&&prev.incarnation_id===i?.incarnation_id&&prev.state&&s){const changed=[...new Set([...Object.keys(s),...Object.keys(prev.state)])].filter(k=>JSON.stringify(s[k])!==JSON.stringify(prev.state[k]));body+=section(f.mode==='replay'?'Adjacent retained owner-state diff':'Same-incarnation sample diff',table(['Field','Previous sample','Current sample'],changed.map(k=>[k,prev.state[k],s[k]]))+widgetSource('UI16'));}
    if(selectedRow)body+=section('Selected record',`<p>${esc(title(selectedRow))} · exact identifiers and actions in the selection inspector.</p>${btn('Clear record','record','')}`,'atlas-record');
    body+=instanceRows(n)+realizationPanel(n);
    if(n.id==='knowledge.discovery')body+=candidateReview();
    if(n.id.startsWith('tooling.'))body+=section('Local tooling',`<p>Build and verify locally; no command execution from this view.</p><pre>mix check
python3 scripts/regenerate.py --check
python3 scripts/check_source.py</pre>${widgetSource('UI43')}`);
    return body;
  }
  function scopeFor(f, n, name, worker){return JSON.stringify([f.context?.vm_id,f.context?.descriptor_revision,f.context?.run_id??null,f.context?.journal_epoch??null,inst(n)?.incarnation_id??null,name,name==='transfer_authority'?f.instances?.['lab.worker-'+(worker||'a')]?.incarnation_id??null:null]);}
  function controls(n){
    const f=safeFrame(),capabilities=descriptor().capabilities.filter(c=>c.targets.includes(n.id));
    if(!capabilities.length)return '<p class="atlas-muted">Read only. No mutation capabilities for this role.</p>'+(n.physical_id?.startsWith('lab.')?commandHistory(n):'');
    const i=inst(n),ready=f.instances?.['lab.controller']?.state?.readiness==='ready';
    const reason=navigation?'Changing view; waiting for server':context().inc||selected?.startsWith('instance:')?'Pinned incarnation is read only':offline||context().mode!=='live'?'Live lab mode required':!fresh?'Disconnected or awaiting fresh sample':awaitingSample?'Awaiting fresh run/owner observation':!i?.incarnation_id?'Lab process unavailable; enable TAX_LAB=1':null;
    if(selected?.startsWith('command:')&&capabilities.some(c=>c.id===selected.slice(8))&&formName!==selected.slice(8)){formName=selected.slice(8);draft={};draftConfirmed=false;draftScope=null;}
    if(!capabilities.some(c=>c.id===formName)) {formName=capabilities[0].id;draft={};draftConfirmed=false;draftScope=null;}
    const c=capabilities.find(c=>c.id===formName);const currentScope=scopeFor(f,n,c.id,draft.worker_id||c.args.worker_id?.values?.[0]);if(draftScope!==null&&currentScope!==draftScope){draft={};draftConfirmed=false;draftScope=null;notice='Run or owner changed; previous draft discarded. Review the current target.';}const active=f.instances?.['lab.controller']?.state?.script?.status==='running';const precondition=c.id==='set_capacity'&&Number(draft.value??c.args.value.min)<(i?.state?.held_count??0)?'Requested capacity below held permits; server may reject':null;const disabled=reason||(!ready&&c.id!=='reset_lab'?'Reset the lab first':null)||(active&&!['cancel_scenario','reset_lab'].includes(c.id)?'Scenario active':null)||pending;
    return `<p>${reason?badge(reason,'warn'):badge(ready?'Ready; commands are real':'Reset required',ready?'live':'warn')}</p><form id="atlas-command-form"><label>Operation<select id="atlas-command-name" ${reason?'disabled':''}>${capabilities.map(x=>`<option value="${esc(x.id)}" ${x.id===formName?'selected':''}>${esc(title(x.id))}</option>`).join('')}</select></label>${Object.entries(c.args).map(([key,sp])=>`<label>${esc(title(key))}${sp.type==='enum'?`<select name="${esc(key)}" ${disabled?'disabled':''}>${sp.values.map(v=>`<option value="${esc(v)}" ${(draft[key]??sp.values[0])===v?'selected':''}>${esc(v)}</option>`).join('')}</select>`:`<input name="${esc(key)}" ${sp.type==='integer'?`type="number" min="${sp.min}" max="${sp.max}" step="1"`:`type="text" maxlength="${sp.max}"`} required value="${esc(draft[key]??(sp.type==='integer'?sp.min:''))}" ${disabled?'disabled':''}>`}</label>`).join('')}${c.confirmation?`<label class="atlas-confirm"><input type="checkbox" name="confirmed" ${draftConfirmed?'checked':''} ${disabled?'disabled':''}> Confirm ${esc(title(c.id))} for current run/incarnation. Reset discards the previous capture.</label>`:''}<button type="submit" ${disabled?'disabled':''}>${pending?'Pending…':'Execute '+esc(title(c.id))}</button><small>${esc(typeof disabled==='string'?disabled:precondition||'Validated on server; acknowledgement is not effect proof.')}</small></form>${notice?`<p role="status" class="atlas-notice">${esc(notice)}</p>`:''}${sourceRefs(c.source_refs)}${commandHistory(n)}`;
  }
  function commandsFor(n){
    const f=safeFrame(),rows=f.instances?.['lab.controller']?.state?.commands||[];
    return rows.filter(c=>n.id==='lab.controller'||c.target===n.id||nodeBy(c.target)?.physical_id===n.physical_id);
  }
  function commandHistory(n){
    const f=safeFrame(),rows=commandsFor(n);
    return `<h3>Recent command outcomes</h3>${rows.length?`<ul>${rows.slice(0,8).map(c=>`<li>${btn(title(c.name),'reference','command-result:'+c.command_id)} ${badge(c.status)} <small>${esc(c.detail)} ${esc(c.domain_outcome||'')}</small>${(f.command_readbacks||[]).filter(r=>r.command_id===c.command_id).map(r=>`<p>${badge(r.domain_outcome)} ${(r.evidence_refs||[]).map(ref=>btn(ref,'event',ref)).join('')}</p>`).join('')}</li>`).join('')}</ul>`:'<p class="atlas-muted">No matching command outcomes in this frame.</p>'}${n.id==='lab.controller'?`<h3>Rejected intents (sanitized)</h3>${table(['Reason','Observed at'],(f.instances?.['lab.controller']?.state?.rejections||[]).map(r=>[r.reason,r.rejected_at_ms?new Date(r.rejected_at_ms).toISOString():'Unavailable']))}`:''}`;
  }
  function commandInspector(id){
    const f=safeFrame(),cmd=(f.instances?.['lab.controller']?.state?.commands||[]).find(c=>c.command_id===id),readbacks=(f.command_readbacks||[]).filter(r=>r.command_id===id),events=evidenceEvents().filter(e=>e.command_id===id||e.fields?.command_id===id);
    const intent=cmd||events.find(e=>e.kind==='command_requested')?.fields;
    const cap=descriptor().capabilities.find(c=>c.id===intent?.name&&c.targets.includes(intent.target));
    return section('Command lifecycle / independent outcomes',`${intent?fields(intent):'<p>Command intent unavailable at this cursor.</p>'}<h3>Retained command records</h3>${[...new Set([...(cmd?.evidence_refs||[]),...events.map(e=>e.event_id)])].map(ref=>btn(ref,'event',ref)).join('')||'<p>No retained command record available.</p>'}<h3>Owner readbacks and correlated outcomes</h3>${readbacks.map(r=>`<article class="atlas-source"><h4>${esc(title(r.domain_outcome))}</h4>${badge(title(r.evidence_kind||"readback"))}${fields(r.observation||r.expectation)}<small>${esc(r.observed_at_ms?new Date(r.observed_at_ms).toISOString():'No sample timestamp')}</small><div>${(r.evidence_refs||[]).map(ref=>btn(ref,'event',ref)).join('')}</div></article>`).join('')||'<p>No matching independent readback at this cursor. Acknowledgement is not domain proof.</p>'}${intent?.target&&nodeBy(intent.target)?focusLink(intent.target,'Open declared target','command-result:'+id):''}${sourceRefs(cap?.source_refs)}`,'atlas-inspector');
  }
  function pureFlow(n){
    if(!n.id.startsWith('core.')&&n.id!=='lab.logic'&&n.id!=='observation.evidence')return '';
    const symbols=n.source_refs.map(sourceBy).filter(s=>s&&s.symbol!=='file'&&s.path.endsWith('.ex'));
    return section('Pure function flow',`<p>Code and model only: no dedicated process, mailbox or observed invocation is implied.</p>${n.id==='lab.logic'?`<p>Activation checks expected epoch, scope and payload before changing authority. Commit checks exact epoch, attempt and owner, then rejects conflict, reuses the recorded effect or commits once.</p>${['activation-epoch','exact-authority','write-scope','matching-payload','effect-reuse'].map(g=>btn(title(g),'reference','guard:'+g)).join('')}`:n.id==='observation.evidence'?'<p>Selected retained prefix and independent point samples → scoped predicates → result with evidence references or unknown.</p>':''}${n.template_refs.map(t=>{const model=nodeBy('template.'+t),m=model?.template_metadata;return `<article class="atlas-source"><h3>${link(model?.id||'templates',model?.title||t)}</h3>${m?.flow?fields(m.flow):''}${m?.assumptions?fields({assumptions:m.assumptions}):''}${m?.laws?.map(l=>`<p><strong>${esc(l.title)}</strong> · ${esc(l.formula)}<br>${esc(l.scope)}</p>`).join('')||''}<a href="${offline?'index.html':'/mechanisms/'+enc(t)}">Open model workbench ↗</a></article>`;}).join('')}<h3>Source-level functions</h3>${symbols.map(s=>link('source:'+s.id,s.symbol+' · '+s.start+'–'+s.end)).join(' · ')||'<p>No mapped function excerpt.</p>'}`,'atlas-pure-flow');
  }
  function detail(n){const i=inst(n);const alias=descriptor().atomic_groups.find(g=>g.members.includes(n.id));const s=i?.state;
    return `${section('Identity / lifecycle',`<div class="atlas-row">${badge(nodeLabel(n),i?.runtime_status==='running'?'live':'neutral')}${badge(i?.quality?.status||'declared')}</div><p>${esc(n.summary)}</p><p><code>${esc(n.id)}</code>${i?.incarnation_id?` · ${btn(i.incarnation_id,'reference','instance:'+i.incarnation_id)}`:''}</p>${alias?`<p class="atlas-notice">${esc(alias.reason)} ${alias.members.map(id=>link(id,nodeBy(id).title)).join(' · ')}</p>`:''}<p class="atlas-muted">${esc(i?.state_origin||'No dedicated runtime state')} · ${esc(ageLabel(i))}${i?.sample_at_ms?` · sampled ${esc(new Date(i.sample_at_ms).toLocaleTimeString())}`:''} · ${esc(i?.quality?.reason||'not an atomic system cut')}</p>`, 'atlas-identity')}${section('State / owner evidence',(s?.phase?`<div class="atlas-state-phase">${esc(title(s.phase))}</div>`:'')+fields(s)+(s?`<details><summary>Inspect individual state fields</summary>${Object.keys(s).map(k=>btn(title(k),'reference','field:'+n.id+':'+k)).join('')}</details>`:''),'atlas-state')}${pureFlow(n)}${roleWidgets(n)}${n.physical_id?.startsWith('lab.')?lawPanel():''}${section('Resources',metricStrip(n)+history(n))}${section('Controls',controls(n),'atlas-controls')}${section('Boundary relationships',`<ul class="atlas-relationships">${relationships(n)}</ul><details><summary>Typed ports</summary>${ports(n)}</details>`)}${section('Implementation',nodeSources(n))}${n.template_refs.length?section('Mechanism templates',n.template_refs.map(t=>`<a class="atlas-template" href="${offline?'index.html':'/mechanisms/'+enc(t)}">${esc(nodeBy('template.'+t)?.title||t)} ↗</a>`).join('')):''}`;
  }
  function currentEvents() {
    const f=safeFrame(), c=f.capture;
    if(eventPage&&c&&eventPage.run===c.run_id&&eventPage.epoch===c.epoch&&(f.mode==='replay'?eventPage.page.position===f.cursor?.pos:eventPage.page.position<=c.head))return eventPage.page.events;
    return f.events||[];
  }
  function timeline() {
    const f=safeFrame(),c=f.capture,events=currentEvents(),lab=f.mode!=='live'||timelineOrigin==='lab'||(timelineOrigin==='auto'&&!!c?.run_id&&(context().route.startsWith('lab')||context().route==='app'||context().route==='observation.capture')), rows=(lab?events:(f.legacy_events||[])).filter(e=>!eventFilter||`${e.kind||e.label} ${e.role||e.mechanism} ${e.event_id}`.toLowerCase().includes(eventFilter.toLowerCase()));
    const cursor=f.cursor?.pos??c?.head??0, page=lab?(eventPage?.page||f.event_page):null, lanes=[...new Set(rows.map(e=>e.role||e.mechanism||'Unassigned'))];
    const laneRows=laneFilter?rows.filter(e=>(e.role||e.mechanism||'Unassigned')===laneFilter):rows;
    const ordered=laneRows.slice().sort((a,b)=>timelineSort==='kind'?String(a.kind||a.label).localeCompare(String(b.kind||b.label)):timelineSort==='subject'?String(a.role||a.mechanism).localeCompare(String(b.role||b.mechanism)):timelineSort==='newest'?(b.capture_pos??b.seq)-(a.capture_pos??a.seq):0);
    const width=Math.max(650,rows.length*25+160),firstTime=rows[0]?.accepted_at_ms,lastTime=rows.at(-1)?.accepted_at_ms;
    const timed=timelineScale==='time'&&Number.isFinite(firstTime)&&Number.isFinite(lastTime)&&lastTime>firstTime&&rows.every(e=>Number.isFinite(e.accepted_at_ms));
    const firstPos=rows[0]?.capture_pos??rows[0]?.seq??0,lastPos=rows.at(-1)?.capture_pos??rows.at(-1)?.seq??firstPos;
    const x=(j,e)=>145+(timed?(e.accepted_at_ms-firstTime)/Math.max(1,lastTime-firstTime):(e.capture_pos??e.seq??j)-firstPos===0?0:((e.capture_pos??e.seq??j)-firstPos)/Math.max(1,lastPos-firstPos))*(width-165),y=e=>30+lanes.indexOf(e.role||e.mechanism||'Unassigned')*35;
    const pos=new Map(laneRows.map((e,j)=>[e.event_id,{x:x(j,e),y:y(e)}]));
    const arrows=laneRows.flatMap(e=>(e.causal_parents||[]).filter(parent=>pos.has(parent)).map(parent=>`<path d="M${pos.get(parent).x} ${pos.get(parent).y} L${pos.get(e.event_id).x} ${pos.get(e.event_id).y}" stroke="currentColor" opacity=".35" fill="none"/>`)).join('');
    const chart=rows.length?`<div class="atlas-graph-scroll"><svg class="atlas-lanes" viewBox="0 0 ${width} ${lanes.length*35+35}" style="min-width:${width}px" role="group" aria-label="Observation swimlanes in accepted order">${lanes.map((lane,j)=>`<text x="5" y="${34+j*35}">${esc(lane)}</text><path d="M140 ${30+j*35} H${width}" stroke="currentColor" opacity=".15"/>`).join('')}${arrows}${laneRows.map((e,j)=>`<g tabindex="0" role="button" aria-label="Inspect position ${esc(e.capture_pos??e.seq)} ${esc(e.kind||e.label)}" data-action="event" data-id="${esc(e.event_id)}" class="atlas-lane-event ${selected===e.event_id||activeEdge()?.id===e.edge_id&&!!e.edge_id?'atlas-lane-selected':''}"><title>${esc(e.kind||e.label)} · ${esc(e.event_id)} · producer sequence ${esc(e.local_seq??'unavailable')}</title><circle cx="${x(j,e)}" cy="${y(e)}" r="9"/><text x="${x(j,e)}" y="${y(e)+4}" text-anchor="middle">${e.kind==='effect_committed'?'◆':e.kind==='message_dropped'?'×':e.kind==='attempt_timeout'?'?':e.producer_gap?'!':'•'}</text></g>`).join('')}</svg></div>`:'';
    return section('Observation timeline',`<div class="atlas-row">${f.mode==='live'?`<label>Observation stream <select id="atlas-timeline-origin"><option value="auto" ${timelineOrigin==='auto'?'selected':''}>Route default</option><option value="lab" ${timelineOrigin==='lab'?'selected':''}>Lab capture</option><option value="legacy" ${timelineOrigin==='legacy'?'selected':''}>Legacy journal</option></select></label>`:''}${badge(lab?'Lab retained owner records':'Legacy journal')}${badge(f.mode==='replay'?'Pinned prefix':f.mode==='fixture'?'Illustrative / declared':'Live head')}${c?badge(`${c.head} retained positions · ${c.status||'historical'}`):''}${f.mode==='replay'&&c?.head>cursor?badge(`LIVE HEAD +${c.head-cursor}`):''}${c?.dropped?badge(`${c.dropped} dropped after cap`,'warn'):''}${c?.gap_count?badge(`${c.gap_count} producer gaps`,'warn'):''}${c?.missing_parent_count?badge(`${c.missing_parent_count} missing parents`,'warn'):''}</div>${c?.collector_loss?`<p class="atlas-notice">Collector loss observed after position ${esc(c.first_loss_after_pos)}; history incomplete.</p>${table(['After position','Reason','Producer sequence'],(c.losses||[]).map(l=>[l.after_pos,l.reason,l.local_seq]))}`:''}${c?.discontinuity?`<p class="atlas-notice">${esc(c.discontinuity)}</p>`:''}<p class="atlas-muted">Acceptance order is not causal order. Arrows only connect explicit parent IDs on this page.</p>${lab&&c?.run_id?`<div class="atlas-row atlas-cursor">${btn('First','seek','0')}${btn('Previous','seek',Math.max(0,cursor-1))}<label>Position <input id="atlas-position" type="range" min="0" max="${dragCapture?.head??c.head}" value="${cursor}" ${offline&&fixturePos===null?'disabled':''}></label><span>${cursor} / ${c.head}</span>${btn('Next','seek',Math.min(c.head,cursor+1))}${btn('Last','seek',c.head)}${context().mode==='fixture'&&fixturePos!==null?btn(playback?'Pause walkthrough':'Play walkthrough','playback'):!offline&&fresh?btn(playback?'Pause replay':'Play replay','playback'):''}${btn('Return live','live','',offline?'disabled':'')}${btn('Export capture','export','',offline||!fresh||f.mode==='fixture'?'disabled':'')}</div>`:''}${page?`<div class="atlas-row">${btn('Older page','event-page',page.older,!page.older||offline?'disabled':'')}${btn('Newer page','event-page',page.newer,page.newer===page.ending||offline?'disabled':'')}<small>Positions ${page.first}–${page.ending}; ${page.omitted_count} outside page · ${page.bytes} encoded bytes</small></div>`:''}<label>Filter this page <input id="atlas-event-filter" type="search" value="${esc(eventFilter)}" placeholder="Kind, role or event ID"></label><div class="atlas-row"><label>Lane <select id="atlas-lane-filter"><option value="">All</option>${lanes.map(l=>`<option ${laneFilter===l?'selected':''}>${esc(l)}</option>`).join('')}</select></label><label>Table order <select id="atlas-event-sort">${['position','newest','subject','kind'].map(v=>`<option ${v===timelineSort?'selected':''}>${v}</option>`).join('')}</select></label><label>Axis <select id="atlas-time-scale"><option value="position" ${timelineScale==='position'?'selected':''}>Accepted position</option><option value="time" ${timelineScale==='time'?'selected':''}>Accepted time</option></select></label><small>${timed?'Collector acceptance time, not causal order':timelineScale==='time'?'Timestamps unavailable; showing positions':'Accepted positions'}</small></div>${chart}${ordered.length?`<div class="atlas-table-wrap"><table aria-label="Selected event page"><thead><tr><th>Position</th><th>Subject</th><th>Observation</th><th>Parent refs</th></tr></thead><tbody>${ordered.map(e=>`<tr data-event="${esc(e.event_id)}"><td>${esc(e.capture_pos??e.seq)}</td><td>${esc(e.role??e.mechanism)}</td><td>${btn(e.kind??e.label,'event',e.event_id)}</td><td>${esc((e.causal_parents||[]).join(', ')||'—')}${e.missing_parents?.length?'<small> Missing parent</small>':''}${e.producer_gap?'<small> Producer sequence gap</small>':''}</td></tr>`).join('')}</tbody></table></div>`:'<p class="atlas-muted">No retained observations at this cursor.</p>'}`,'atlas-timeline');
  }
  function eventGuard(e){return e.fields?.guard_id||(['permit_rejected','resize_rejected'].includes(e.kind)&&['capacity','held_exceeds_capacity'].includes(e.fields?.reason)?'pool-capacity':e.kind==='reconcile_unresolved'&&e.fields?.reason==='nonmatching_effect'?'matching-reply':null);}
  function inspector(){if(selected?.startsWith('instance:'))return instanceInspector(selected);if(selected?.startsWith('metric:'))return metricInspector(selected);const reference=referenceInspector(selected);if(reference)return reference;const d=descriptor();const n=nodeBy(selected);const e=d.edges.find(e=>e.id===selected);const ev=evidenceEvents().find(e=>e.event_id===selected);
    if(n)return section('Selected node',`<h3>${esc(n.title)}</h3><p>${esc(n.summary)}</p>${badge(nodeLabel(n))}<p>${link(n.id,'Open interior / circuit')}</p><ul class="atlas-relationships">${relationships(n)}</ul>${nodeSources(n,2)}<h3>Typed ports</h3>${ports(n)}`,'atlas-inspector');
    if(e){const a=nodeBy(e.from.node),b=nodeBy(e.to.node),group=collapsedEdges.find(row=>row.members.includes(e.id));return section('Boundary spotlight',`<p>${badge(e.kind)} ${esc(e.label)}</p><p>${esc(e.from.port)} → ${esc(e.to.port)}</p><p>Boundary observations below distinguish intent, delivery, result and suppression.</p>${group?.members.length>1?`<p>${group.members.length} declared boundaries collapsed here; select an exact boundary:</p>${group.members.map(id=>btn(descriptor().edges.find(x=>x.id===id).label,'edge',id)).join('')}`:''}${evidenceEvents().filter(r=>r.edge_id===e.id).map(r=>`<p>${btn(r.kind+' · '+(r.capture_pos??r.seq),'event',r.event_id)} <small>${esc(r.observed_at_ms?new Date(r.observed_at_ms).toISOString():'No timestamp')} · ${esc(r.role||'Unassigned')}</small></p>`).join('')||'<p>No matching activity in selected page.</p>'}<div class="atlas-split"><div><h3>${link(a.id,a.title)}</h3><small>${esc(ageLabel(inst(a)))}</small>${fields(inst(a)?.state)}${focusLink(a.id,'Open source endpoint','edge:'+e.id)}</div><div><h3>${link(b.id,b.title)}</h3><small>${esc(ageLabel(inst(b)))}</small>${fields(inst(b)?.state)}${focusLink(b.id,'Open destination endpoint','edge:'+e.id)}</div></div><p>${esc(e.boundary_notes)}</p>${sourceRefs(e.source_refs)}`,'atlas-inspector');}
    const sample=(safeFrame().evidence||[]).find(x=>x.id===selected);if(sample)return section('Independent sample reference',fields(sample)+btn('Inspect exact sampled incarnation','reference','instance:'+sample.incarnation_id)+(nodeBy(sample.subject)?link(sample.subject,'Open sampled role'):'')+sourceRefs(descriptor().event_kinds?.[sample.subject]?.snapshot?.source_refs),'atlas-inspector');if(selected?.startsWith('baseline:')){const role=selected.slice(9),report=safeFrame().owner_reports?.[role];if(report&&!report.event_id)return section('Reset baseline',fields(report),'atlas-inspector');}if(ev)return section('Event evidence',`<p>${badge(ev.provenance||'observed')} ${esc(ev.kind||ev.label)}</p>${fields(ev)}${eventGuard(ev)?btn('Inspect exact guard','reference','guard:'+eventGuard(ev)):''}${(ev.command_id||ev.fields?.command_id)?btn('Inspect command lifecycle','reference','command-result:'+(ev.command_id||ev.fields.command_id)):''}${(ev.causal_parents||[]).map(ref=>btn('Inspect parent '+ref,'event',ref)).join('')}${ev.missing_parents?.length?'<p class="atlas-notice">Missing parent: unavailable in retained prefix.</p>':''}${sourceRefs(ev.source_anchor_ids||descriptor().event_kinds?.[ev.role]?.[ev.kind]?.source_refs)}${ev.capture_pos!=null?btn('Pin this observation','seek',ev.capture_pos):''}${ev.edge_id?btn('Open boundary','edge',ev.edge_id):''}${ev.role&&nodeBy(ev.role)?link(ev.role,'Open observed role'):''}`,'atlas-inspector');
    return section('Selection inspector',selected?'<p>Selected evidence is unavailable in this page or context. No substitution was made.</p>':'<p>Select a graph node, edge, or observation to inspect its implementation and evidence.</p>','atlas-inspector');
  }
  function coverage(){const d=descriptor();const q=query.toLowerCase();return section('Codebase coverage',`<p>${d.coverage.length} file mappings. Declared associations are not runtime coverage.</p><details><summary>Widget bindings and verification</summary><ul>${(d.widgets||[]).map(w=>`<li>${btn(w.id,'reference','widget:'+w.id)} ${esc(w.binding)} · ${esc(w.coverage)} · ${esc(w.verification)}</li>`).join('')}</ul></details><div class="atlas-table-wrap"><table><thead><tr><th>Path</th><th>Mapped nodes</th><th>Coverage</th></tr></thead><tbody>${d.coverage.filter(r=>r.path.toLowerCase().includes(q)).map(r=>`<tr><td>${esc(r.path)}</td><td>${r.nodes.map(id=>link(id,id)).join(' · ')}</td><td>${esc(r.coverage)}</td></tr>`).join('')}</tbody></table></div>`);}
  function sources(){const q=query.toLowerCase();const rows=descriptor().sources.filter(s=>(s.path+' '+s.symbol).toLowerCase().includes(q));const page=rows.slice(0,120);return section('Source index',`<p>${rows.length} matching exact excerpts. ${rows.length>120?'First 120 shown; search by path or symbol.':''}</p><div class="atlas-table-wrap"><table><thead><tr><th>File / range</th><th>Symbol</th><th>Backlinks</th></tr></thead><tbody>${page.map(s=>`<tr><td>${link('source:'+s.id,`${s.path}:${s.start}–${s.end}`)}</td><td>${esc(s.symbol)}</td><td>${s.nodes.map(id=>link(id,id)).join(' · ')}</td></tr>`).join('')}</tbody></table></div>`);}
  function focusLink(route,label,focus){return `<a data-nav="${esc(route)}" data-focus="${esc(focus)}" href="${esc(href(route,{focus,inc:focus.startsWith('instance:')?focus.slice(9):null}))}">${esc(label)}</a>`;}
  function associationTarget(a){
    const d=descriptor();
    if(a.subject_kind==='edge'){const e=d.edges.find(x=>x.id===a.subject_id);return e?`${btn(a.subject_id,'edge',a.subject_id)} <a data-nav="${esc(e.from.node)}" data-focus="edge:${esc(e.id)}" href="${esc(href(e.from.node,{focus:'edge:'+e.id}))}">Open owning boundary</a>`:esc(a.subject_id);}
    if(a.subject_kind==='port'){
      const node=d.nodes.find(n=>n.ports.some(port=>n.id+':'+port===a.subject_id));
      return node?focusLink(node.id,a.subject_id,'port:'+a.subject_id):esc(a.subject_id);
    }
    if(a.subject_kind==='command'){
      const cap=d.capabilities.find(c=>c.id===a.subject_id);
      return cap?cap.targets.map(t=>`<a data-nav="${esc(t)}" data-focus="command:${esc(cap.id)}" href="${esc(href(t,{focus:'command:'+cap.id}))}">${esc(a.subject_id+' · '+t)}</a>`).join(' · '):esc(a.subject_id);
    }
    if(a.subject_kind==='event'){
      const split=a.subject_id.lastIndexOf(':'),role=a.subject_id.slice(0,split),kind=a.subject_id.slice(split+1);
      const events=currentEvents().filter(e=>e.role===role&&e.kind===kind);
      return `${focusLink(role,a.subject_id,'event-kind:'+a.subject_id)} ${events.map(e=>btn(e.event_id,'event',e.event_id)).join('')}`;
    }
    if(a.subject_kind==='guard')return (d.guards.find(g=>g.id===a.subject_id)?.targets||[]).map(t=>focusLink(t,a.subject_id+' · '+t,'guard:'+a.subject_id)).join(' · ');
    if(a.subject_kind==='candidate')return focusLink('knowledge.discovery',a.subject_id,'candidate:'+a.subject_id);
    if(['law','widget'].includes(a.subject_kind)){const targets=d.nodes.filter(n=>n.detail_widgets?.includes(a.subject_id)||(a.subject_kind==='law'&&n.template_refs?.includes(d.laws.find(l=>l.id===a.subject_id)?.mechanism)));return targets.length?targets.map(n=>focusLink(n.id,a.subject_id+' · '+n.title,a.subject_kind+':'+a.subject_id)).join(' · '):btn(a.subject_id,'reference',a.subject_kind+':'+a.subject_id);}
    return esc(a.subject_id);
  }
  function referenceInspector(id){
    const d=descriptor(),f=safeFrame();
    if(id?.startsWith('command-result:'))return commandInspector(id.slice(15));
    if(id?.startsWith('record:')){
      const key=id.slice(7),n=nodeBy(context().route);
      if(key.startsWith('scenario:')){const scenario=d.scenarios?.find(x=>x.id===key.slice(9));return section('Scenario definition',scenario?fields(scenario)+prepareButton('Prepare scenario','lab.controller','run_scenario',{scenario_id:scenario.id})+widgetSource('UI45'):'<p>Scenario unavailable.</p>','atlas-inspector');}
      if(key.startsWith('barrier:')){const script=inst(nodeBy('lab.controller'))?.state?.script;return section('Scenario barrier',script&&script.id===key.slice(8)?fields(script)+(script.observed?.evidence_refs||[]).map(ref=>btn(ref,'event',ref)).join('')+widgetSource('UI45'):'<p>Barrier unavailable at this cursor.</p>','atlas-inspector');}
      return section('Selected record',n?recordActions(n,key):'<p>Open the owning role to inspect a record.</p>','atlas-inspector');
    }
    if(id?.startsWith('port:')){
      const key=id.slice(5),split=key.indexOf(':'),n=nodeBy(key.slice(0,split)),port=key.slice(split+1);
      const edges=d.edges.filter(e=>[e.from,e.to].some(p=>p.node===n?.id&&p.port===port));
      return section('Typed port',`<h3>${esc(port)}</h3>${n?link(n.id,n.title):''}${edges.map(e=>`<article><p>${btn(e.label,'edge',e.id)} ${esc(e.from.node)} → ${esc(e.to.node)}</p>${focusLink(e.from.node,'Open caller / producer','edge:'+e.id)} · ${focusLink(e.to.node,'Open callee / receiver','edge:'+e.id)}${sourceRefs(e.source_refs)}</article>`).join('')||'<p>No mapped boundary.</p>'}`,'atlas-inspector');
    }
    if(id?.startsWith('resource:')||id?.startsWith('field:')){
      const [kind,role,...parts]=id.split(':'),field=parts.join(':'),n=nodeBy(role),i=inst(n),value=kind==='field'?i?.state?.[field]:metricValues(n)?.[field];
      const prior=f.mode==='replay'?f.prior_owner_reports?.[n?.physical_id]:diffPrevious[n?.physical_id];
      const comparable=kind==='field'&&i?.incarnation_id&&prior?.incarnation_id===i.incarnation_id;
      return section(kind==='field'?'State field evidence':'Resource observation',`<h3>${esc(title(field))}</h3>${n?link(role,n.title):''}${fields({value,previous:comparable?prior.state?.[field]:null,incarnation:i?.incarnation_id,quality:i?.quality?.status,observed_at_ms:i?.sample_at_ms??f.assembled_at_ms})}<p>${kind==='field'?'Previous value only from a comparable same-incarnation report.':'Aggregate values are point observations, not a consistent cut.'}</p>${kind==='resource'&&n&&i?history(n,i):''}${n?nodeSources(n):''}${widgetSource(kind==='field'?'UI16':'UI27')}`,'atlas-inspector');
    }
    if(id?.startsWith('event-kind:')){const key=id.slice(11),split=key.lastIndexOf(':'),role=key.slice(0,split),kind=key.slice(split+1),meta=d.event_kinds?.[role]?.[kind];if(meta)return section('Observed event kind',`<p>${esc(key)} · declared emission site, not a claim of occurrence.</p>${evidenceEvents().filter(e=>e.role===role&&e.kind===kind).map(e=>btn(e.event_id,'event',e.event_id)).join('')||'<p>No matching retained event at this cursor.</p>'}${sourceRefs(meta.source_refs)}`,'atlas-inspector');}
    if(id?.startsWith('phase:')){
      const [,role,phase]=id.split(':'),n=nodeBy(role),i=inst(n);
      const phases={idle:['No attempt admitted; new owner starts idle.','worker_restarted','A valid owner-bound grant may be installed.','admitted'],admitted:['Exact grant installed; request not yet sent.','job_admitted','Dispatch must match the selected grant and current authority.','running'],running:['Correlated request sent; effect and reply are distinct.','request_sent','Matching result or matching unknown notification; otherwise timeout.','done / rejected / unknown'],unknown:['Outcome not established; permit retained.','attempt_timeout / outcome_unknown','Matching reply or matching positive Store lookup; no effect at lookup does not settle the outcome.','done / rejected'],done:['Matching successful reply or positive reconciliation.','reply_observed / attempt_reconciled','A new valid owner-bound grant may be installed.','admitted'],rejected:['Definitive matching rejection observed.','reply_observed','A new valid owner-bound grant may be installed.','admitted']};
      const row=phases[phase];if(!row)return '';
      const kinds=row[1].split(' / '),events=evidenceEvents().filter(e=>e.role===role&&kinds.includes(e.kind)&&(e.post_state?.phase===phase||e.kind!=='reply_observed'&&e.kind!=='attempt_reconciled'));
      return section('Declared worker phase',`<h3>${esc(title(phase))}</h3><p>${esc(row[0])}</p>${fields({entering_event:row[1],guard:row[2],possible_next:row[3]})}${badge(i?.state?.phase===phase?'Selected observed phase':'Not selected observed phase')}<p>Protocol phase is distinct from process lifecycle.</p>${events.map(e=>btn(e.kind,'event',e.event_id)).join('')||'<p>No matching entry report retained in this frame.</p>'}${['exact-authority','matching-reply'].map(g=>btn(g,'reference','guard:'+g)).join('')}${sourceRefs(kinds.flatMap(k=>d.event_kinds?.[role]?.[k]?.source_refs||[]))}`,'atlas-inspector');
    }
    const law=d.laws?.find(l=>id==='law:'+l.id||id===l.id);
    if(law){const result=(f.laws||[]).find(l=>l.law_id===law.id);return section('Scoped law evidence',`<h3>${esc(law.title)}</h3>${result?badge(result.status)+fields(result)+(result.evidence_refs||[]).map(ref=>btn(ref,'event',ref)).join(''):'<p>No evaluated result in this frame.</p>'}${sourceRefs(law.source_refs)}`,'atlas-inspector');}
    const guard=d.guards?.find(g=>id==='guard:'+g.id||id===g.id);
    if(guard){const matches=evidenceEvents().filter(e=>eventGuard(e)===guard.id);return section('Guard and matching observations',`<h3>${esc(title(guard.id))}</h3><p>Declared predicate; only matching retained outcomes below establish an observed guard result.</p>${matches.map(e=>btn(e.kind+' · '+e.capture_pos,'event',e.event_id)).join('')||'<p>No matching guard outcome in this frame.</p>'}${guard.targets.map(t=>focusLink(t,nodeBy(t).title,'guard:'+guard.id)).join(' · ')}${sourceRefs(guard.source_refs)}`,'atlas-inspector');}
    const groups=[['command',d.capabilities],['law',d.laws],['guard',d.guards],['candidate',d.discovery_candidates],['widget',d.widgets]];
    for(const [kind,rows] of groups){const row=rows?.find(r=>r.id===id||`${kind}:${r.id}`===id);if(row)return section(`${title(kind)} mapping`,fields(Object.fromEntries(Object.entries(row).filter(([k])=>k!=='source_refs')))+(kind==='guard'?(row.targets||[]).map(t=>focusLink(t,'Open '+t,'guard:'+row.id)).join(' · '):kind==='candidate'?focusLink('knowledge.discovery','Open candidate review','candidate:'+row.id):kind==='command'?(row.targets||[]).map(t=>focusLink(t,'Open '+t,'command:'+row.id)).join(' · '):'')+sourceRefs(row.source_refs), 'atlas-inspector');}
    return '';
  }
  function sourcePage(id){const s=sourceBy(id);if(!s)return section('Source unavailable','<p>Source ID is not mapped.</p>');return section('Exact source excerpt',sourceCard(s)+`${sourceReturn?btn('Return to previous view','source-return'):''}<h3>Reverse associations</h3><ul>${s.nodes.map(id=>`<li>${link(id,nodeBy(id)?.title||id)}</li>`).join('')}</ul><h3>Boundary, command and widget associations</h3><ul>${(descriptor().source_associations||[]).filter(a=>a.anchor_id===s.id&&a.subject_kind!=='node').map(a=>`<li>${esc(a.subject_kind)}: ${associationTarget(a)}</li>`).join('')}</ul><h3>Other anchors in this file</h3><ul>${descriptor().sources.filter(x=>x.path===s.path&&x.id!==s.id).map(x=>`<li>${link('source:'+x.id,`${x.symbol} · lines ${x.start}–${x.end}`)}</li>`).join('')}</ul>`);}
  function render(){if(!data?.descriptor)return;const d=descriptor(),ctx=context(),f=safeFrame(),route=ctx.route,n=nodeBy(route),repo=data.source?.repository,rev=data.source?.revision;const crumb=n?path(n):[nodeBy('app')];const isCircuit=n&&(n.id==='app'||n.parent_id==='app');const isSource=route.startsWith('source:');let body;
    if(route==='sources')body=sources();else if(isSource)body=sourcePage(route.slice(7));else if(route==='coverage')body=coverage();else if(route==='templates')body=section('Mechanism library',`<p>Models and disposable fixtures; not running process instances.</p><div class="atlas-tiles">${allChildren('templates').map(t=>`<article><h3>${link(t.id,t.title)}</h3><p>${esc(t.summary)}</p><a href="${offline?'index.html':'/mechanisms/'+enc(t.template_refs[0])}">Open workbench ↗</a></article>`).join('')}</div>`);else if(!n)body=section('Not found',`<p>Unknown atlas route. ${link('app','Return to system')}</p>`);else if(isCircuit)body=`${section(n.id==='app'?'Whole running system':'Subsystem circuit',`<p>${esc(n.summary)}</p>${metricStrip(n)}${graph(route)}`)}${section('Roles and subsystem interiors',`<div class="atlas-tiles">${allChildren(route).map(c=>{const i=inst(c);return `<article><h3>${link(c.id,c.title)}</h3>${safeFrame().aggregates?.groups?.[c.id]?badge(`${safeFrame().aggregates.groups[c.id].mapped_processes} mapped processes`):''}${badge(nodeLabel(c),i?.runtime_status==='running'?'live':'neutral')}<p>${esc(c.summary)}</p>${i?.state?.phase?`<p>Phase: ${esc(i.state.phase)}</p>`:''}${c.physical_id?`<small>${esc(c.physical_id)}</small>`:''}<div>${link(c.id,'Open view')}</div></article>`;}).join('')}</div>`)}${instanceRows(n)}${route==='lab'?section('Lab entry',`<p>Explicitly opt in using TAX_LAB=1. No run starts on navigation.</p>${link('lab.controller','Open controller to reset and submit jobs')}${ctx.mode==='fixture'?btn('Illustrative lost-reply walkthrough','fixture-start','lost-reply')+(d.fixture_sequences||[]).map(seq=>btn(seq.title,'fixture-start',seq.id)).join(''):''}`)+lawPanel():''}${timeline()}`;else body=`${section('Role and neighbors',graph(route))}${detail(n)}${timeline()}`;
    const input=document.activeElement,focusId=input?.id,focusName=input?.name,selectionStart=input?.selectionStart,selectionEnd=input?.selectionEnd;const scroll=root.querySelector('#atlas-graph-scroll');if(scroll&&!navigation&&!restoringCamera)graphScroll={left:scroll.scrollLeft,top:scroll.scrollTop};const pageScroll=window.scrollY;
    patchAtlas(root,`<a class="skip-link" href="#atlas-main">Skip to atlas</a><header class="atlas-top"><div><a class="atlas-brand" data-nav="app" href="${esc(href('app'))}">tax <small>/ living codebase atlas</small></a><p>${rev?`Commit <code>${esc(rev.slice(0,12))}</code> ${btn('Copy commit','copy-commit')}`:'Local source metadata unavailable'} ${data.source?.dirty?badge('Dirty checkout','warn'):''}</p></div><div class="atlas-top-right">${badge(offline?(fixturePos!==null?'Offline · illustrative':'Offline · declared only'):!fresh?'Disconnected':ctx.mode==='live'?'Live · point samples':ctx.mode==='replay'?'Replay · retained prefix':(fixturePos!==null?'Fixture · illustrative':'Fixture · declared only'),fresh&&ctx.mode==='live'?'live':'neutral')}${repo&&/^https:\/\/github\.com\/[\w.-]+\/[\w.-]+$/.test(repo)?`<a href="${esc(repo)}" target="_blank" rel="noopener noreferrer">Repository ↗</a>`:''}<a href="${esc(offline?'index.html':'/mechanisms/admission')}">Workbench ↗</a></div></header><div class="atlas-shell"><aside class="atlas-sidebar"><label for="atlas-search">Search codebase</label><input id="atlas-search" type="search" placeholder="Role, file, symbol, edge…" value="${esc(query)}" autocomplete="off">${search()}${tree()}</aside><main id="atlas-main"><div class="atlas-breadcrumb">${crumb.filter(Boolean).map(c=>link(c.id,c.title)).join(' / ')}${!n?' / '+esc(isSource?'Source excerpt':title(route)):''}</div><div class="atlas-page-title"><h1>${esc(n?.title||(isSource?'Source atlas':title(route)))}</h1><span>${n?.id==='app'?'SCALE 0':n?.parent_id==='app'?'SCALE 1':n?'SCALE 2':'SOURCE / DETAIL'}</span></div><div class="atlas-row atlas-context">${badge(f.provenance||'declared')}${badge('Not an atomic cut')}${f.assembled_at_ms?`<span>Sample ${esc(new Date(f.assembled_at_ms).toLocaleTimeString())}</span>`:''}<span>${esc(f.quality?.status||'No frame')}</span>${!offline&&ctx.mode!=='live'?btn('Return live','live'):''}${!offline&&ctx.mode==='live'?btn('Declared view','fixture'):''}${ctx.inc?btn('Clear incarnation pin','unpin'):''}</div>${body}</main><aside class="atlas-inspector">${inspector()}</aside></div>${clipboardNotice?`<p role="status" class="atlas-notice">${esc(clipboardNotice)}</p>`:''}<footer class="atlas-footer">${esc(d.descriptor_revision.slice(0,23))}… · ${d.nodes.length} nodes · ${d.edges.length} declared edges · ${d.coverage.length} mapped files · Local observations are partial.</footer>`,dragging);
    const newScroll=root.querySelector('#atlas-graph-scroll');if(newScroll){newScroll.scrollLeft=graphScroll.left;newScroll.scrollTop=graphScroll.top;}window.scrollTo(0,pageScroll);restoringCamera=false;
    if(focusId||focusName){const candidate=focusId?document.getElementById(focusId):[...root.querySelectorAll('[name]')].find(x=>x.name===focusName);if(candidate&&!candidate.disabled){candidate.focus({preventScroll:true});if(selectionStart!=null&&candidate.setSelectionRange)try{candidate.setSelectionRange(selectionStart,selectionEnd);}catch{}}}
  }
  function cameraKey(id){return `tax-atlas:${descriptor().descriptor_revision}:${id}`;}
  function rememberCamera(){if(!data)return;const scroll=root.querySelector('#atlas-graph-scroll');if(scroll)graphScroll={left:scroll.scrollLeft,top:scroll.scrollTop};const key=cameraKey(context().route),value={zoom,graphScroll,selected,listOnly,selectedRow};cameras.set(key,value);try{sessionStorage.setItem(key,JSON.stringify(value));}catch{}}
  function restoreCamera(id){restoringCamera=true;const key=cameraKey(id);let c=cameras.get(key);try{c=c||JSON.parse(sessionStorage.getItem(key));}catch{}zoom=c?.zoom||1;graphScroll=c?.graphScroll||{left:0,top:0};selected=c?.selected||null;selectedRow=c?.selectedRow||null;listOnly=!!c?.listOnly;}
  function nav(id,changes={},options={}){
    if(!options.playing)pausePlayback();
    rememberCamera();eventPage=null;pageToken++;
    const old=context(),same=id===old.route;
    if(id.startsWith('source:')&&!old.route.startsWith('source:'))sourceReturn={route:old.route,context:{...old,focus:focusValue()}};
    const next={...old,route:id,...changes,focus:Object.hasOwn(changes,'focus')?changes.focus:(same||id.startsWith('source:')?focusValue():null),inc:Object.hasOwn(changes,'inc')?changes.inc:(same||id.startsWith('source:')?old.inc:null)};
    if(offline){
      data={...data,context:next};if(!same)restoreCamera(id);
      if(next.focus)selected=decodeFocus(next.focus);else if(Object.hasOwn(changes,'focus'))selected=null;
      selectedRow=/^record:(permit|job|scope|message):/.test(selected||'')?selected.slice(7):null;
      formName='';draft={};notice='';
      writeHash(offlineHash(next),!!options.replace);
      render();return;
    }
    const url=routeURL(descriptor(),old,id,{...next});
    if(url===location.pathname+location.search){render();if(options.playing)schedulePlayback();return;}
    if(patchNavigation){
      navigation={context:next,playing:!!options.playing};render();patchNavigation(url,!!options.replace);
    }else location.assign(url);
  }
  function writeHash(hash,replace=false){
    if(location.hash===hash)return;
    // Some content-only hosts disable History methods. Keep the renderer
    // usable there without claiming actual browser-history validation.
    try{const method=replace?'replaceState':'pushState';if(typeof history[method]==='function'){history[method](null,'',hash);return;}}catch{}
    try{writtenHash=hash;location.hash=hash;}catch{writtenHash=null;}
  }
  function offlineHash(ctx){
    const params=new URLSearchParams();
    if(ctx.lens&&ctx.lens!=='architecture')params.set('lens',ctx.lens);
    if(ctx.focus)params.set('focus',ctx.focus);
    if(ctx.inc)params.set('inc',ctx.inc);
    if(fixturePos!==null){params.set('fixture',fixtureName);params.set('pos',fixturePos);}
    return '#'+enc(ctx.route)+(params.size?'?'+params:'');
  }
  function seek(pos,playing=false){
    if(!playing)pausePlayback();const c=currentCapture();
    if(fixturePos!==null&&context().mode==='fixture'&&Number.isInteger(pos)&&pos>=0&&pos<fixtureFrames().length){
      fixturePos=pos;eventPage=null;
      if(offline)writeHash(offlineHash({...context(),focus:focusValue()}),playing);
      else if(patchNavigation){nav(context().route,{fixture:fixtureName,fixture_pos:pos},{playing,replace:playing});return;}
      render();return;
    }
    if(!offline&&fresh&&!navigation&&c?.run_id&&Number.isInteger(pos)&&pos>=0&&pos<=c.head){
      nav(context().route,{mode:'replay',run:c.run_id,epoch:c.epoch,pos},{playing,replace:playing&&context().mode==='replay'});
    }
  }
  function requestPage(ending){const f=safeFrame(),c=f.capture;if(!c||offline||!fresh)return;const token=++pageToken,position=eventPage?.page.position??f.cursor?.pos??c.head;dispatch({action:'event_page',run:c.run_id,epoch:c.epoch,position,ending},r=>{const current=safeFrame().capture;if(token!==pageToken||!current||current.run_id!==c.run_id||current.epoch!==c.epoch)return;if(r?.ok&&r.run===c.run_id&&r.epoch===c.epoch){eventPage=r;render();}else{notice=r?.message||'Page unavailable';render();}});}
  const click=e=>{const a=e.target.closest('[data-nav]');if(a&&(offline||patchNavigation)&&!e.ctrlKey&&!e.metaKey&&!e.shiftKey&&!e.altKey){e.preventDefault();nav(a.dataset.nav,a.dataset.focus?{focus:a.dataset.focus,inc:a.dataset.focus.startsWith('instance:')?a.dataset.focus.slice(9):null}:{});return;}if(a)rememberCamera();const b=e.target.closest('[data-action]');if(!b)return;const id=b.dataset.id;switch(b.dataset.action){case 'select':case 'edge':case 'reference':selectEvidence(id);break;case 'event':{
      const c=safeFrame().capture,ev=evidenceEvents().find(r=>r.event_id===id),prefix=c?.epoch+':',pos=id.startsWith(prefix)?Number(id.slice(prefix.length)):null;
      if(c&&Number.isInteger(pos)&&pos>0&&pos<=(safeFrame().cursor?.pos??c.head)&&(!ev||safeFrame().mode==='live')){selected=id;seek(pos);break;}
      selectEvidence(id);break;}case 'review-candidate':{const [candidateId,decision]=id.split('|'),c=descriptor().discovery_candidates?.find(x=>x.id===candidateId);if(c&&!offline&&fresh&&context().mode==='live'&&context().route==='knowledge.discovery'){dispatch({action:'review_candidate',review:{id:c.id,revision:c.revision,decision,note:reviewNotes.get(c.id)??data.reviews?.[c.id]?.note??''}},r=>{if(r?.ok){data={...data,reviews:r.reviews};reviewNotes.delete(c.id);}reviewStatus=r?.ok?'Session-local review saved':r?.message||'Review unavailable';render();});}break;}case 'open-selected':nav(id);break;case 'up':nav(nodeBy(context().route)?.parent_id||'app');break;case 'prepare-command':prepareCommand(id);break;case 'record':if(id.startsWith('widget:'))selectEvidence(id);else if(id.startsWith('instance:')||id.startsWith('child:'))selectEvidence('instance:'+id.slice(id.indexOf(':')+1));else if(id.startsWith('scenario:'))selectEvidence('record:'+id);else if(id)selectEvidence('record:'+id);else{selected=null;selectedRow=null;nav(context().route,{focus:null},{replace:true});}break;case 'clear-spotlight':selected=focusBeforeSpotlight;focusBeforeSpotlight=null;nav(context().route,{focus:focusValue()},{replace:true});break;case 'center':{const el=[...root.querySelectorAll('.atlas-node')].find(x=>x.dataset.id===selected);el?.scrollIntoView({block:'nearest',inline:'center'});rememberCamera();break;}case 'source-return':if(sourceReturn)nav(sourceReturn.route,sourceReturn.context);break;case 'zoom':zoom=id==='fit'?1:Math.min(2,Math.max(.75,zoom+(id==='in'?.25:-.25)));render();rememberCamera();break;case 'list':listOnly=!listOnly;render();rememberCamera();break;case 'seek':seek(Number(id));break;case 'event-page':requestPage(Number(id));break;case 'playback':togglePlayback();break;case 'fixture-start':pausePlayback();fixtureName=id||'lost-reply';fixturePos=0;eventPage=null;selected=null;if(offline){data.context={...context(),focus:null,inc:null};writeHash(offlineHash(context()));}else if(patchNavigation){nav(context().route,{fixture:fixtureName,fixture_pos:0,focus:null,inc:null});break;}render();break;case 'copy-commit':copy(data.source?.revision);break;case 'copy-source':copy(sourceLocation(sourceBy(id),data.source).url);break;case 'unpin':nav(context().route,{focus:null,inc:null});break;case 'live':nav(context().route,{mode:'live',run:null,epoch:null,pos:null,focus:null,inc:null});break;case 'fixture':nav(context().route,{mode:'fixture'});break;case 'export':{const c=safeFrame().capture;if(c&&fresh)dispatch({action:'export_capture',run:c.run_id,epoch:c.epoch},r=>{if(r?.ok){const blob=new Blob([JSON.stringify(r.capture,null,2)],{type:'application/json'});const url=URL.createObjectURL(blob);const a=document.createElement('a');a.href=url;a.download='tax-lab-capture.json';a.click();URL.revokeObjectURL(url);}else{notice=r?.message||'Export unavailable';render();}});break;}}};
  const keyboard=e=>{const b=e.target.closest('[data-action]');
    if(e.target.id==='atlas-search'&&['ArrowDown','ArrowUp','Enter'].includes(e.key)){
      const matches=[...root.querySelectorAll('.atlas-search-results a,.atlas-search-results button')];if(!matches.length)return;e.preventDefault();
      if(e.key==='Enter'){(matches[Math.max(0,searchIndex)]||matches[0]).click();return;}
      searchIndex=(searchIndex+(e.key==='ArrowDown'?1:matches.length-1))%matches.length;matches[searchIndex].focus();return;
    }
    if(e.target.closest('.atlas-search-results')&&['ArrowDown','ArrowUp'].includes(e.key)){
      const matches=[...root.querySelectorAll('.atlas-search-results a,.atlas-search-results button')];e.preventDefault();searchIndex=(matches.indexOf(e.target)+(e.key==='ArrowDown'?1:matches.length-1))%matches.length;matches[searchIndex]?.focus();return;
    }
    if(e.key==='Escape'){if(query){query='';searchIndex=-1;render();root.querySelector('#atlas-search')?.focus();return;}if(activeEdge()){selected=focusBeforeSpotlight;focusBeforeSpotlight=null;}else if(selected)selected=null;else if(nodeBy(context().route)?.parent_id){nav(nodeBy(context().route).parent_id);return;}nav(context().route,{focus:focusValue(),inc:context().inc},{replace:true});}else if(b&&b.tagName.toLowerCase()==='g'&&(e.key==='Enter'||e.key===' ')){e.preventDefault();if(e.key==='Enter'&&b.dataset.action==='select'&&selected===b.dataset.id)nav(b.dataset.id);else b.dispatchEvent(new MouseEvent('click',{bubbles:true}));}};
  const input=e=>{if(e.target.dataset.reviewNote){reviewNotes.set(e.target.dataset.reviewNote,e.target.value);return;}if(e.target.id==='atlas-search'){query=e.target.value;searchIndex=-1;render();}else if(e.target.id==='atlas-event-filter'){eventFilter=e.target.value;render();}else if(e.target.closest('#atlas-command-form')&&e.target.name){if(e.target.name==='confirmed')draftConfirmed=e.target.checked;else draft[e.target.name]=e.target.value;draftScope=scopeFor(safeFrame(),nodeBy(context().route),formName,draft.worker_id);}};
  const change=e=>{if(e.target.id==='atlas-lens'){nav(context().route,{lens:e.target.value});}else if(e.target.id==='atlas-timeline-origin'){timelineOrigin=e.target.value;laneFilter='';render();}else if(e.target.id==='atlas-event-sort'){timelineSort=e.target.value;render();}else if(e.target.id==='atlas-time-scale'){timelineScale=e.target.value;render();}else if(e.target.id==='atlas-lane-filter'){laneFilter=e.target.value;render();}else if(e.target.id==='atlas-command-name'){selected=null;formName=e.target.value;draft={};draftConfirmed=false;draftScope=scopeFor(safeFrame(),nodeBy(context().route),formName);render();}else if(e.target.id==='atlas-position'){const pos=Number(e.target.value);const captured=dragCapture;dragging=false;const c=safeFrame().capture;if(captured&&(!c||c.run_id!==captured.run_id||c.epoch!==captured.epoch)){notice='Dragged position unavailable: capture changed.';dragCapture=null;render();return;}seek(pos);dragCapture=null;render();}};
  const submit=e=>{if(e.target.id!=='atlas-command-form')return;e.preventDefault();if(navigation||pending||awaitingSample||!fresh||offline||context().mode!=='live'||context().inc||selected?.startsWith('instance:'))return;const n=nodeBy(context().route),c=descriptor().capabilities.find(c=>c.id===formName&&c.targets.includes(n?.id)),i=inst(n);if(!c||!i?.incarnation_id)return;const raw=new FormData(e.target),args={};for(const [key,sp] of Object.entries(c.args))args[key]=sp.type==='integer'?Number(raw.get(key)):String(raw.get(key)??'');const f=safeFrame();if(draftScope!==null&&draftScope!==scopeFor(f,n,c.id,args.worker_id)){draft={};draftConfirmed=false;draftScope=null;notice='Run or owner changed; review the current target.';render();return;}pending=true;const token=++commandToken;draftScope=null;draftConfirmed=false;notice='Awaiting server outcome; do not resend.';render();const command_id=crypto.randomUUID();dispatch({action:'atlas_command',request:{schema_version:'1.0.0',command_id,expected_context:{vm_id:f.context?.vm_id,descriptor_revision:f.context?.descriptor_revision,run_id:f.context?.run_id??null},target:{logical_id:n.id,expected_incarnation_id:i.incarnation_id},name:c.id,args,expected_worker_incarnation_id:c.id==='transfer_authority'?f.instances?.['lab.worker-'+args.worker_id]?.incarnation_id:null,confirmed:raw.get('confirmed')==='on'}},r=>{if(token!==commandToken)return;pending=false;const ack=r?.command_context;const changed=ack&&((ack.run_id??null)!==(f.context?.run_id??null)||ack.readiness!==readiness(f));if(changed||!r||(!r.ok&&/stale|unknown|unavailable/.test(r.message||''))){awaitingSample={vm:f.context?.vm_id,frame:f.frame_id,run:ack?(ack.run_id??null):undefined,readiness:ack?.readiness,at:ack?.observed_at_ms};if(sampleReady(safeFrame(),awaitingSample))awaitingSample=null;}notice=r?.message||'Outcome unknown; inspect owners before acting again.';render();});};
  const hash=()=>{
    if(!offline||!data)return;
    if(writtenHash&&location.hash===writtenHash)return;writtenHash=null;
    let id;const [raw,queryString]=location.hash.slice(1).split('?');try{id=decodeURIComponent(raw)||'app';}catch{return;}
    if(!(nodeBy(id)||['sources','coverage','templates'].includes(id)||id.startsWith('source:')))return;
    pausePlayback();rememberCamera();const params=new URLSearchParams(queryString),lens=params.get('lens'),oldRoute=context().route;
    fixtureName=params.get('fixture')||'lost-reply';const pos=params.has('pos')?Number(params.get('pos')):null;
    fixturePos=Number.isInteger(pos)&&pos>=0&&pos<fixtureFrames().length?pos:null;
    data.context={...context(),route:id,lens:lenses.includes(lens)?lens:'architecture',focus:params.get('focus'),inc:params.get('inc')};
    if(oldRoute!==id){restoreCamera(id);selectedRow=null;}
    selected=decodeFocus(params.get('focus'));selectedRow=/^record:(permit|job|scope|message):/.test(selected||'')?selected.slice(7):null;eventPage=null;render();
  };
  const down=e=>{if(e.target.id==='atlas-position'){pausePlayback();dragging=true;dragCapture={...safeFrame().capture};}};const cancel=()=>{dragging=false;dragCapture=null;render();};root.addEventListener('pointerdown',down);root.addEventListener('pointercancel',cancel);root.addEventListener('click',click);root.addEventListener('keydown',keyboard);root.addEventListener('input',input);root.addEventListener('change',change);root.addEventListener('submit',submit);if(offline)window.addEventListener('hashchange',hash);window.addEventListener('pagehide',rememberCamera);
  return {
    update(payload,options={}){
      if(!payload)return;
      const first=!data,oldFrame=data?.frame,oldContext=data?.context,oldStream=oldFrame?.context?.stream_id,newStream=payload.frame?.context?.stream_id;
      if(options.refresh){retiredStreams.clear();navigation=null;}
      else if(data){
        if(Number.isInteger(payload.view_seq)&&Number.isInteger(data.view_seq)&&payload.view_seq<data.view_seq)return;
        if(newStream&&retiredStreams.has(newStream))return;
        if(oldStream&&newStream===oldStream&&payload.frame?.frame_seq<oldFrame?.frame_seq&&payload.view_seq===data.view_seq)return;
      }
      if(oldStream&&newStream&&oldStream!==newStream){retiredStreams.add(oldStream);if(retiredStreams.size>8)retiredStreams.delete(retiredStreams.values().next().value);}
      const changedRoute=oldContext?.route!==payload.context?.route,changedView=contextKey(oldContext)!==contextKey(payload.context);
      if(data&&changedRoute)rememberCamera();
      const oldScope=scopeKey(oldFrame),newScope=scopeKey(payload.frame);
      data={...data,...payload,descriptor:payload.descriptor||data?.descriptor};
      if(!offline&&context().mode==='fixture'&&(first||changedView)){fixtureName=context().fixture||'lost-reply';const pos=context().fixture_pos;fixturePos=Number.isInteger(pos)&&pos>=0&&pos<fixtureFrames().length?pos:null;}else if(!offline&&context().mode!=='fixture')fixturePos=null;
      if(oldScope!==newScope||changedView){eventPage=null;pageToken++;if(oldScope!==newScope)selectedRow=null;}
      if(oldFrame?.frame_id!==data.frame?.frame_id){diffPrevious=oldScope===newScope&&oldFrame?.mode==='live'&&data.frame?.mode==='live'?oldFrame.instances||{}:{};}
      if(awaitingSample&&sampleReady(safeFrame(),awaitingSample))awaitingSample=null;
      if(first||changedRoute){restoreCamera(context().route);if(changedRoute){formName='';draft={};draftConfirmed=false;draftScope=null;}}
      if((first||changedView)&&(data.context.focus||data.context.inc))selected=decodeFocus(data.context.focus)||'instance:'+data.context.inc;else if(changedView&&oldContext?.focus&&!changedRoute)selected=null;
      if(first||changedView)selectedRow=/^record:(permit|job|scope|message):/.test(selected||'')?selected.slice(7):null;
      if(preparation&&changedRoute&&context().route!==preparation.target)preparation=null;
      applyPreparation();
      if(first&&offline&&location.hash)hash();
      if(navigation&&contextKey(navigation.context)===contextKey(context()))navigation=null;
      else if(navigation&&changedView){navigation=null;pausePlayback();}
      if(playback){const c=safeFrame().capture;if(!c||c.run_id!==playback.run||c.epoch!==playback.epoch)pausePlayback();else if(!navigation&&(changedView||!playTimer))schedulePlayback();}
      render();
    },
    setConnected(value){fresh=value;if(!value){pausePlayback();navigation=null;if(pending){commandToken++;pending=false;const f=safeFrame();awaitingSample={vm:f.context?.vm_id,frame:f.frame_id};notice='Disconnected; command outcome unknown. No automatic retry.';}}render();},
    destroy(){pausePlayback();commandToken++;root.removeEventListener('pointerdown',down);root.removeEventListener('pointercancel',cancel);root.removeEventListener('click',click);root.removeEventListener('keydown',keyboard);root.removeEventListener('input',input);root.removeEventListener('change',change);root.removeEventListener('submit',submit);window.removeEventListener('hashchange',hash);window.removeEventListener('pagehide',rememberCamera);}
  };
}
