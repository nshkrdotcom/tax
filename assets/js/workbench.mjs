// One renderer for every mechanism. No protocol-specific HTML, no runtime evaluation.
const esc = v => String(v ?? '').replace(/[&<>"']/g, ch => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch]));
const enc = v => esc(v);
const fmt = v => esc(JSON.stringify(v, null, 2));
const button = (label, action, attrs='', cls='') => `<button class="${cls}" data-action="${action}" ${attrs}>${label}</button>`;
const tabs = (items, current, action) => items.map(([id,label])=>button(esc(label),action,`data-id="${enc(id)}" aria-pressed="${id===current}"`,id===current?'selected':'')).join('');
const familyOrder = ['Architecture','OTP machinery','Distributed primitives','Tax itself'];
const icon = (name) => ({Architecture:'◇','OTP machinery':'⊞','Distributed primitives':'⎔','Tax itself':'◎'}[name]||'·');
const getSource = c => c.sources[0];
const modeNames = {model:'Model / walkthrough',run:'Real command',observe:'Observe live'};
const readable = v => v===null?'null':v===undefined?'Not sampled':typeof v==='object'?JSON.stringify(v):String(v);
const textFit = (v,width) => String(v).length>22 ? `textLength="${width}" lengthAdjust="spacingAndGlyphs"` : '';
const eventKey = f => f?.event_id || f?.frame_id || null;

// Lenses consume the same stable descriptors and cursor records. They do not run a model.
function drawQuorum(card, state, member, provenance) {
  const q=card.quorum;
  const picked=q.members.find(m=>m.id===member);
  const cells=q.members.map(m=>`<tr><th scope="row">${button(esc(m.id),'member',`data-id="${enc(m.id)}" aria-pressed="${member===m.id}"`)}</th><td>${esc(m.role)}</td>${q.fields.map(k=>`<td><code>${esc(readable(state[k]?.[m.id]))}</code></td>`).join('')}</tr>`).join('');
  return `<section class="quorum-view"><p class="muted">${esc(provenance)} · Threshold ${q.threshold} of ${q.members.length}. Missing entries are not votes or accepts.</p><div class="quorum-context">${q.context.map(k=>`<div><span>${esc(k)}</span><strong>${esc(readable(state[k]))}</strong></div>`).join('')}</div><table class="lens-table"><caption>Member state at execution cursor</caption><thead><tr><th>Member</th><th>Role</th>${q.fields.map(k=>`<th>${esc(k)}</th>`).join('')}</tr></thead><tbody>${cells}</tbody></table>${picked?`<div class="member-inspector"><h3>Selected member ${esc(picked.id)} · ${esc(picked.role)}</h3>${q.fields.map(k=>`<p>${esc(k)}: <code>${esc(readable(state[k]?.[member]))}</code></p>`).join('')}<p class="muted">Inspection does not change execution cursor. Not a real distributed deployment.</p></div>`:''}</section>`;
}

function drawSequence(card, frames, i, model) {
  const known=new Set(frames.map(eventKey).filter(Boolean));
  const cells=frames.map((f,j)=>{
    const lane=card.lanes.find(l=>l.nodes.includes(f.node));
    const parents=(f.causal_parents||[]).map(id=>`${id}${known.has(id)?'':' (not retained)'}`);
    const missing=(f.missing_parents||[]).map(id=>`${id} (not retained at append)`);
    return `<tr class="${j===i?'cursor-row':''}"><th scope="row">${button(String(model?j:f.seq),'seek',`data-index="${j}" data-event-key="${esc(eventKey(f)||j)}" aria-current="${j===i?'step':'false'}" aria-label="Inspect ${esc(f.label)}"`)}</th><td>${esc(lane?.title||'Unknown role')}</td><td>${esc(f.label)}<small>${esc(f.provenance||'observed')} · ${esc(eventKey(f)||'no event ID')}</small></td><td>${parents.concat(missing).map(esc).join('<br>')||'No causal evidence supplied'}</td></tr>`;
  }).join('');
  return `<section class="sequence-view"><p class="muted">Lane and explicit parent references only. Row order does not establish causality. Local outcomes may remain unknown.</p><table class="lens-table"><caption>${model?'Scenario sequence':'Retained observation sequence'}</caption><thead><tr><th>Step</th><th>Lane</th><th>Local outcome</th><th>Causal parent evidence</th></tr></thead><tbody>${cells}</tbody></table>${frames.length?'':'<p>No frames retained.</p>'}</section>`;
}

function manifestView(m, o, fresh) {
  if(!m) return '';
  const retained=new Set(o.events.map(eventKey));
  return `<section class="panel manifest"><div class="panel-head"><div><span class="kicker">RUN / EVIDENCE</span><h2>Run manifest</h2></div><span class="tag">${esc(m.status)}</span>${button('Export run','export',m.status==='running'||!fresh?'disabled':'')}</div><div class="manifest-body"><p><code>${esc(m.run_id)}</code> · ${esc(m.kind)} · ${esc(m.scenario)}</p><p>${esc(m.message||'Experiment running')}</p><p>Started ${esc(new Date(m.started_at_ms).toISOString())}${m.ended_at_ms?' · ended '+esc(new Date(m.ended_at_ms).toISOString()):''}</p><p class="${m.observation_gap?'evidence-warning':'muted'}">${m.observation_gap?'Observation gap: journal unavailable, lost samples, incomplete run or epoch changed.':'No detected collector boundary; completeness not established.'}</p><details data-focus-key="manifest"><summary>Manifest and capture accounting</summary><pre>${fmt({...m,comparison:undefined})}</pre></details>${m.comparison.length?`<h3>Independent probes / derived claims</h3><p class="muted">Exact field comparison at isolated command barriers. Not an independent implementation of the transition.</p><table class="lens-table"><caption>Model expectation versus sampled owner state</caption><thead><tr><th>Step</th><th>Outcome</th><th>Expected</th><th>Sampled</th></tr></thead><tbody>${m.comparison.map(x=>`<tr><th>${x.index}</th><td>${esc(x.status)}${x.command_outcome?`<small>${esc(x.command_outcome.replaceAll('_',' '))} · ${esc(x.sample_status)}</small>`:''}<small>${esc(x.event_id||'No journal record')}${x.event_id&&!retained.has(x.event_id)?' · outside current retained window':''}</small></td><td><code>${esc(readable(x.expected))}</code></td><td><code>${esc(readable(x.observed))}</code></td></tr>`).join('')}</tbody></table>`:'<p class="muted">No independent comparison for this adapter or incomplete run.</p>'}</div></section>`;
}

function drawGraph(card, active, previous, inspected, seen, modeled, zoom) {
  const byId=Object.fromEntries(card.nodes.map(n=>[n.id,n]));
  const w=176, h=66;
  function endpoint(a,b){const dx=b.x-a.x,dy=b.y-a.y;const t=1/Math.max(Math.abs(dx)/(w/2+3),Math.abs(dy)/(h/2+3),.0001);return [a.x+dx*t,a.y+dy*t]}
  const edges=card.edges.map(e=>{
    const a=byId[e.source], b=byId[e.target];
    const [x1,y1]=endpoint(a,b),[x2,y2]=endpoint(b,a);
    const reverse=card.edges.some(r=>r.source===e.target&&r.target===e.source);
    const dx=x2-x1,dy=y2-y1, len=Math.hypot(dx,dy)||1;
    const bend=reverse?34:0;
    const cx=(x1+x2)/2-dy/len*bend,cy=(y1+y2)/2+dx/len*bend;
    const path=`M${x1} ${y1} Q${cx} ${cy} ${x2} ${y2}`;
    const on=modeled&&previous===e.source&&active===e.target;
    const visited=modeled&&seen.some((n,i)=>i>0&&seen[i-1]===e.source&&n===e.target);
    const tx=(x1+2*cx+x2)/4,ty=(y1+2*cy+y2)/4-(reverse?0:9);
    const tw=Math.min(135,Math.max(38,e.label.length*5.8+14));
    return `<g class="edge ${on?'active':visited?'visited':''} ${e.kind==='ownership'?'ownership':''}"><title>${esc(e.label)}</title><path class="edge-base" d="${path}" marker-end="url(#arrow-${on?'active':'idle'})"/>${on?`<path class="edge-flow" d="${path}"/>`:''}<g class="edge-label"><rect x="${tx-tw/2}" y="${ty-10}" width="${tw}" height="18" rx="5"/><text x="${tx}" y="${ty+2.5}" text-anchor="middle" ${textFit(e.label,tw-8)}>${esc(e.label)}</text></g></g>`;
  }).join('');
  const nodes=card.nodes.map(n=>{
    const on=n.id===active, picked=n.id===inspected, passed=seen.includes(n.id);
    return `<g class="graph-node ${esc(n.tone)} ${on?'active':''} ${picked?'inspected':''} ${passed?'visited':''}" tabindex="0" role="button" aria-label="Inspect ${esc(n.title)}" aria-pressed="${picked}" data-action="inspect" data-id="${enc(n.id)}" transform="translate(${n.x-w/2} ${n.y-h/2})"><title>${esc(n.title)} · ${esc(n.subtitle)}</title><rect class="node-frame" x="0" y="0" width="${w}" height="${h}" rx="11"/><rect class="inspection-ring" x="-5" y="-5" width="${w+10}" height="${h+10}" rx="14"/><circle class="node-dot" cx="13" cy="14" r="3"/><text class="node-caption" x="23" y="18">${on?'CURSOR':picked?'INSPECTED':passed?'VISITED':'STATE'}</text><text class="node-title" x="13" y="38" ${textFit(n.title,150)}>${esc(n.title)}</text><text class="node-sub" x="13" y="54" ${textFit(n.subtitle,150)}>${esc(n.subtitle)}</text></g>`;
  }).join('');
  return `<svg class="machinery" style="width:${zoom*100}%" viewBox="0 0 780 325" role="group" aria-label="${esc(card.title)} diagram"><defs><pattern id="grid" width="20" height="20" patternUnits="userSpaceOnUse"><path d="M20 0H0V20" fill="none" stroke="#69788c" stroke-opacity=".13" stroke-width=".65"/></pattern><marker id="arrow-idle" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="5" markerHeight="5" orient="auto-start-reverse"><path d="M1 1L9 5L1 9" fill="none" stroke="#68758a" stroke-width="1.4"/></marker><marker id="arrow-active" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse"><path d="M1 1L9 5L1 9" fill="none" stroke="#a9b9fb" stroke-width="1.4"/></marker></defs><rect x="0" y="0" width="780" height="325" fill="url(#grid)"/><rect x="10" y="12" width="760" height="299" rx="12" class="boundary"/><text x="25" y="30" class="lane-label">${esc(card.lens.toUpperCase())} / CURATED SEMANTICS</text>${edges}${nodes}</svg>`;
}

// Keep existing nodes (including their text nodes) when the projection changes.
// A retained event is keyed by its event ID, never its current array offset.
function domKey(node) {
  if(node.nodeType!==Node.ELEMENT_NODE)return null;
  if(node.id)return `id:${node.id}`;
  if(node.dataset.focusKey)return `details:${node.dataset.focusKey}`;
  if(node.dataset.action)return `action:${node.dataset.action}:${node.dataset.eventKey||node.dataset.id||node.dataset.index||''}`;
  return null;
}
function compatible(a,b) {
  return a.nodeType===b.nodeType && (a.nodeType!==Node.ELEMENT_NODE ||
    (a.localName===b.localName && a.namespaceURI===b.namespaceURI &&
     (domKey(a)||domKey(b)?domKey(a)===domKey(b):a.classList[0]===b.classList[0])));
}
function patchNode(old,next,dragging) {
  if(old.isEqualNode(next) && !old.matches?.('input,textarea') && !old.querySelector?.('input,textarea'))return;
  if(old.nodeType!==Node.ELEMENT_NODE){if(old.nodeValue!==next.nodeValue)old.nodeValue=next.nodeValue;return;}
  const scrub=dragging&&old.id==='tax-scrub';
  const preserve=name=>scrub&&['value','min','max'].includes(name);
  for(const attr of [...old.attributes])if(!preserve(attr.name)&&!next.hasAttributeNS(attr.namespaceURI,attr.localName))old.removeAttributeNS(attr.namespaceURI,attr.localName);
  for(const attr of [...next.attributes])if(!preserve(attr.name)&&old.getAttributeNS(attr.namespaceURI,attr.localName)!==attr.value)old.setAttributeNS(attr.namespaceURI,attr.name,attr.value);
  patchChildren(old,next,dragging);
  if(!scrub&&old.matches('input,textarea')&&old.value!==next.value)old.value=next.value;
}
function patchChildren(parent,next,dragging) {
  const remaining=[...parent.childNodes];
  let cursor=parent.firstChild;
  for(const child of next.childNodes){
    const key=domKey(child);
    const i=remaining.findIndex(node=>domKey(node)===key&&compatible(node,child));
    if(i<0){parent.insertBefore(child.cloneNode(true),cursor);continue;}
    const node=remaining.splice(i,1)[0];
    if(node!==cursor)parent.insertBefore(node,cursor);
    patchNode(node,child,dragging);
    cursor=node.nextSibling;
  }
  for(const node of remaining)node.remove();
}
function patchMarkup(root,html,dragging) {
  const template=document.createElement('template');
  template.innerHTML=html;
  patchChildren(root,template.content,dragging);
}

export function mountWorkbench(root, dispatch, logo='/assets/tax.svg') {
  let data=null, query='', inspected=null, tab='knowledge', sourceIndex=0, zoom=1, playing=false, timer=null, evidenceId=null, follow=true, lastKey='', waiting=false, connected=true, awaitingFresh=false, lens='graph', member=null, lastEpoch=null, epochWarning=false, draft=null, candidateId=null, reviewNote=null, scrubGesture=null;
  const announcements=document.createElement('div');
  announcements.className='sr-only';
  announcements.innerHTML='<div role="status" aria-atomic="true" id="tax-announcement"></div><div role="status" aria-atomic="true" id="tax-evidence-announcement"></div>';
  const surface=document.createElement('div');
  root.replaceChildren(announcements,surface);
  root=surface;
  const announce=(id,message)=>{const node=announcements.querySelector('#'+id);if(node.textContent!==message)node.textContent=message;};
  const send=(action,extra={})=>{if(connected&&!awaitingFresh)dispatch({action,...extra});};
  const stop=()=>{playing=false;clearInterval(timer);timer=null;};
  const seek=i=>{if(!data)return;if(data.mode==='model'){send('seek',{index:i});}else{const ev=data.observation.events[i];if(!ev)return;evidenceId=ev.event_id;follow=false;render();}};
  function togglePlay(){if(!connected||awaitingFresh||data.mode!=='model'||matchMedia('(prefers-reduced-motion: reduce)').matches)return;if(playing){stop();render();return;}if(data.session.cursor>=data.session.frames.length-1){send('seek',{index:0});}playing=true;timer=setInterval(()=>{if(!data||data.mode!=='model'||data.session.cursor>=data.session.frames.length-1){stop();render();return;}if(!waiting){waiting=true;send('seek',{index:data.session.cursor+1});}},850);render();}
  function handle(action, el){
    const id=el.dataset.id;
    if((!connected||awaitingFresh)&&!data.preview)return;
    switch(action){
      case 'select':if(id!==data.session.card.id){stop();send('select',{id});}break;
      case 'scenario':if(id!==data.session.scenario||data.session.inputs){stop();send('scenario',{id});}break;
      case 'mode':if(id!==data.mode){stop();follow=true;evidenceId=null;send('mode',{mode:id});}break;
      case 'run':stop();follow=true;send('run');break;
      case 'cancel':send('cancel');break;
      case 'lens':lens=id;render();break;
      case 'member':member=id;render();break;
      case 'candidate':candidateId=id;reviewNote=null;tab='discovery';render();break;
      case 'discover-source':{const source=data.session.card.sources[sourceIndex];candidateId=data.discovery?.candidates.find(x=>x.file.path===source.path)?.id||'no-match';tab='discovery';render();break;}
      case 'review':{const candidate=data.discovery?.candidates.find(x=>x.id===candidateId);if(candidate)send('review',{id:candidate.id,revision:candidate.revision,decision:id,note:root.querySelector('#tax-review-note')?.value||''});break;}
      case 'export':{if(!data.manifest)return;const m=data.manifest,o=data.run_observation||data.observation;const bundle={manifest:m,observation:{...o,events:o.events.filter(x=>x.run_id===m.run_id&&x.mechanism===m.mechanism)}};const url=URL.createObjectURL(new Blob([JSON.stringify(bundle,null,2)],{type:'application/json'}));const a=document.createElement('a');a.href=url;a.download=`tax-${m.run_id}.json`;a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);break;}
      case 'configure':{const capacity=Number(root.querySelector('#tax-capacity').value);const actions=root.querySelector('#tax-schedule').value.split(/\n/).filter(x=>x.trim()).map(x=>{const [op,key,...extra]=x.trim().split(/\s+/);return extra.length?{op,key,extra}:{op,key};});send('configure',{inputs:{capacity,actions}});break;}
      case 'pulse':send('pulse');break;
      case 'sample':send('sample');break;
      case 'check':send('check');break;
      case 'seek':stop();seek(Number(el.dataset.index));break;
      case 'prev':stop();seek(currentIndex()-1);break;
      case 'next':stop();seek(currentIndex()+1);break;
      case 'reset':stop();seek(0);break;
      case 'play':togglePlay();break;
      case 'inspect':inspected=id;tab='knowledge';render();break;
      case 'return':inspected=null;render();break;
      case 'tab':tab=id;if(id==='source'&&data.mode!=='model'){const event=data.observation.events[currentIndex()];const idx=data.session.card.sources.findIndex(x=>x.id===event?.source_anchor);if(idx>=0)sourceIndex=idx;}render();break;
      case 'source':sourceIndex=Number(id);tab='source';render();break;
      case 'zoom-in':zoom=Math.min(1.8,zoom+.2);render();break;
      case 'zoom-out':zoom=Math.max(1,zoom-.2);render();break;
      case 'zoom-reset':zoom=1;render();break;
      case 'follow':follow=true;evidenceId=null;epochWarning=false;render();break;
    }
  }
  function currentIndex(){if(data.mode==='model')return data.session.cursor;const events=data.observation.events;return follow?events.length-1:events.findIndex(e=>e.event_id===evidenceId);}
  const click=e=>{const el=e.target.closest('[data-action]');if(el&&!el.disabled&&root.contains(el))handle(el.dataset.action,el);};
  const keydown=e=>{if(!data||!connected||awaitingFresh||e.target.matches('input,textarea,select,button,a,summary'))return;const el=e.target.closest('[data-action]');if(el&&(e.key==='Enter'||e.key===' ')){e.preventDefault();handle(el.dataset.action,el);return;}if(e.key==='ArrowRight'||e.key==='ArrowLeft'){e.preventDefault();stop();seek(Math.max(0,Math.min((data.mode==='model'?data.session.frames.length:data.observation.events.length)-1,currentIndex()+(e.key==='ArrowRight'?1:-1))));}};
  const input=e=>{if(e.target.id==='tax-review-note')reviewNote=e.target.value;if(e.target.id==='tax-capacity'||e.target.id==='tax-schedule'){draft={capacity:root.querySelector('#tax-capacity').value,schedule:root.querySelector('#tax-schedule').value};}if(e.target.id==='tax-search'){query=e.target.value;render();}if(e.target.id==='tax-scrub'){
    stop();
    const index=Number(e.target.value);
    if(scrubGesture?.ids){
      const id=scrubGesture.ids[index];
      if(id){evidenceId=id;follow=false;render();}
    }else seek(index);
  }};
  // Freeze the gesture's index-to-ID mapping until release. A heartbeat may
  // append/evict records, but must not retarget the user's native range drag.
  const startScrub=e=>{
    if(e.target.id!=='tax-scrub'||e.target.disabled||e.button!==0)return;
    scrubGesture={pointer:e.pointerId,ids:data.mode==='model'?null:data.observation.events.map(ev=>ev.event_id)};
    stop();
  };
  const endScrub=e=>{
    if(!scrubGesture||(e.type!=='blur'&&e.pointerId!==scrubGesture.pointer))return;
    scrubGesture=null;render();
  };
  root.addEventListener('click',click);root.addEventListener('keydown',keydown);root.addEventListener('input',input);
  root.addEventListener('pointerdown',startScrub);
  window.addEventListener('pointerup',endScrub);window.addEventListener('pointercancel',endScrub);window.addEventListener('blur',endScrub);
  function update(next, authoritative=false){
    if(!connected||(awaitingFresh&&!authoritative))return;
    const key=`${next.session_id||'preview'}/${next.session.card.id}/${next.session.scenario}/${next.mode}/${next.run||''}/${JSON.stringify(next.session.inputs||null)}`;
    const sameCard=data?.session.card.id===next.session.card.id;
    const sameSelection=sameCard&&data?.session_id===next.session_id&&data.session.scenario===next.session.scenario;
    const accepted=next.input_validation?.status==='accepted'&&data?.input_validation?.attempt!==next.input_validation.attempt;
    if(!sameSelection||accepted||JSON.stringify(data?.session.inputs||null)!==JSON.stringify(next.session.inputs||null))draft=null;
    if(key!==lastKey){
      scrubGesture=null;
      inspected=null;sourceIndex=0;evidenceId=null;follow=true;zoom=1;lastKey=key;
      if(!sameCard){lens='graph';member=null;candidateId=null;reviewNote=null;}
      epochWarning=false;lastEpoch=null;
    }
    const epoch=next.observation.epoch;
    if(epoch&&lastEpoch&&epoch!==lastEpoch)epochWarning=true;
    if(epoch)lastEpoch=epoch;
    data=next;waiting=false;awaitingFresh=false;render();
  }
  function render(){
    if(!data)return;
    const {session:s,mode,observation:o}=data,c=s.card,model=mode==='model',events=o.events||[],i=currentIndex();
    const frames=model?s.frames:events;
    const frame=frames[i]||null, active=frame?.node||null, previous=frames[i-1]?.node||null;
    const lostPin=!model&&!follow&&!!evidenceId&&i<0;
    const fresh=connected&&!awaitingFresh;
    const reduced=matchMedia('(prefers-reduced-motion: reduce)').matches;
    const picked=c.nodes.find(n=>n.id===(inspected||active))||c.nodes.find(n=>n.id===c.initial);
    const seen=frames.slice(0,i+1).map(f=>f.node).filter(Boolean);
    const scenario=c.scenarios.find(x=>x.id===s.scenario)||c.scenarios[0];
    const source=c.sources[sourceIndex]||getSource(c);
    const count=frames.length;
    const canRun=fresh&&c.runtime==='execute'&&!data.busy&&!data.preview;
    const canCheck=fresh&&model&&!s.inputs&&!data.preview&&!data.check&&s.frames.some(f=>f.provenance==='modeled');
    const canSample=fresh&&['journal','liveview'].includes(c.id)&&!data.preview;
    const canPulse=fresh&&['admission','genserver'].includes(c.id)&&!data.busy&&!data.preview;
    const origin=!fresh?'STALE / NOT LIVE':data.preview?'OFFLINE FIXTURE':model?(frame?.provenance==='modeled'?'EXECUTABLE MODEL':'CURATED WALKTHROUGH'):'OBSERVED / PARTIAL';
    const activeElement=document.activeElement;
    const focusables=()=>[...root.querySelectorAll('button,a,input,textarea,summary,[tabindex]')];
    const focusKey=el=>JSON.stringify([el.id,el.dataset.action,el.dataset.id,el.dataset.eventKey||el.dataset.index,el.getAttribute('href'),el.closest('details')?.dataset.focusKey,el.matches('summary')&&!el.closest('details')?.dataset.focusKey?el.textContent.trim():null,el.closest('.timeline,.sequence-view,.sidebar,.inspector,.control-panel,.transport,.graph-actions')?.className,el.classList.contains('diagram-scroll')?'diagram':null]);
    const focus=activeElement&&root.contains(activeElement)?{key:focusKey(activeElement),position:focusables().indexOf(activeElement),start:activeElement.selectionStart,end:activeElement.selectionEnd}:null;
    const inputOpen=root.querySelector('.input-editor')?.open;
    const manifestOpen=root.querySelector('.manifest-body details')?.open;
    const openLaws=[...root.querySelectorAll('details.law[open]')].map(x=>x.querySelector('.law-id')?.textContent);
    const scroll={nav:root.querySelector('.nav-scroll')?.scrollTop||0,navX:root.querySelector('.nav-scroll')?.scrollLeft||0,graph:root.querySelector('.diagram-scroll')?.scrollLeft||0,events:root.querySelector('.event-scroll')?.scrollTop||0,inspector:root.querySelector('.inspector-content')?.scrollTop||0};
    const openDetails=[...root.querySelectorAll('details[data-focus-key][open]')].map(x=>x.dataset.focusKey);
    const q=query.trim().toLowerCase();
    const filtered=data.catalog.filter(x=>[x.title,x.family,x.description,x.id].join(' ').toLowerCase().includes(q));
    const nav=familyOrder.map(f=>{const items=filtered.filter(x=>x.family===f);return items.length?`<div class="nav-group"><div class="nav-label">${icon(f)} <span>${esc(f)}</span><small>${items.length}</small></div>${items.map(x=>`<button class="nav-item ${x.id===c.id?'current':''}" data-action="select" data-id="${enc(x.id)}" ${x.id===c.id?'aria-current="page"':''}><span class="nav-mark"></span><span>${esc(x.title)}</span><small title="${esc(x.runtime)}">${x.runtime==='execute'?'●':x.runtime==='observe'?'◎':'◇'}</small></button>`).join('')}</div>`:''}).join('');
    const lawRows=c.laws.map(l=>{const v=model&&!data.preview?frame?.laws?.[l.id]:undefined;const status=v===true?'Holds at step':v===false?'Violated':'Not evaluated';return `<details data-focus-key="law-${esc(l.id)}" class="law" ${openLaws.includes(l.id)?'open':''}><summary><span class="law-id">${esc(l.id)}</span><b>${esc(l.title)}</b><span class="law-status ${v===true?'holds':v===false?'violated':''}">${status}</span></summary><div class="law-body"><div class="formula">${esc(l.formula)}</div><h4>Assumptions</h4><ul>${l.assumptions.map(x=>`<li>${esc(x)}</li>`).join('')}</ul><h4>Derivation sketch</h4><ol>${l.derivation.map(x=>`<li>${esc(x)}</li>`).join('')}</ol><p>${esc(l.scope)}</p></div></details>`}).join('');
    const state=frame?(model?frame.state:frame.fields)||{}:{};
    const before=frames[i-1]?(model?frames[i-1].state:frames[i-1].fields)||{}:{};
    const keys=Object.keys(state);
    const values=keys.length?keys.map(k=>`<div class="state-row"><span>${esc(k)}</span><code class="${JSON.stringify(state[k])!==JSON.stringify(before[k])?'changed':''}">${esc(readable(state[k]))}</code></div>`).join(''):`<p class="muted empty-small">${model?'No executable state in this walkthrough.':'No observed fields at this cursor.'}</p>`;
    const tiles=[['LOCAL OBSERVATION',picked.observation],['WHAT IS ESTABLISHED',picked.known],['WHAT REMAINS UNKNOWN',picked.unknown],['PROTOCOL ACTION',picked.action]].map(([k,v],idx)=>`<div class="tile ${idx===2?'uncertain':''}"><h3>${esc(k)}</h3><p>${esc(v)}</p></div>`).join('');
    const currentDraft=draft||{capacity:s.inputs?.capacity||2,schedule:(s.inputs?.actions||scenario.actions).map(a=>`${a.op} ${a.key}`).join('\n')};
    const rejected=data.input_validation?.status==='rejected';
    const invalidAttrs=rejected?'aria-invalid="true" aria-describedby="tax-input-help tax-input-error"':'aria-describedby="tax-input-help"';
    const inputEditor=['admission','genserver'].includes(c.id)?`<details data-focus-key="inputs" class="input-editor" ${draft||s.inputs||inputOpen?'open':''}><summary>Finite simulation inputs ${s.inputs?'· custom schedule active':''}</summary><p id="tax-input-help">Capacity 1–4. One acquire/release and key A–D per line, at most 16 actions. Apply before running.</p><label>Capacity <input id="tax-capacity" ${invalidAttrs} type="number" min="1" max="4" value="${enc(currentDraft.capacity)}" ${data.preview?'disabled':''}></label><label for="tax-schedule">Schedule</label><textarea id="tax-schedule" ${invalidAttrs} rows="5" maxlength="320" ${data.preview?'disabled':''}>${esc(currentDraft.schedule)}</textarea>${button('Apply validated inputs','configure',fresh&&!data.preview?'':'disabled')}${data.preview?'<p class="muted">Input execution requires BEAM.</p>':''}${rejected?`<p id="tax-input-error" class="evidence-warning">${esc(data.input_validation.message)}; previously accepted input is unchanged.</p>`:''}</details>`:'';
    const d=data.discovery;
    const candidate=candidateId===null?d?.candidates.find(x=>x.mechanism===c.id):d?.candidates.find(x=>x.id===candidateId);
    if(candidate&&!candidateId)candidateId=candidate.id;
    const discoveryHtml=d?`<div class="kicker">STATIC SOURCE INDEX</div><p class="muted">${d.stale?'Stale index: regenerate before review.':`Trusted snapshot · ${d.parser==='ast-v1'?'AST syntax':'lexical'} evidence, not proof.`}</p><p class="muted">${esc(d.revision)} · ${d.diagnostics?.length||0} unresolved diagnostics</p><div class="candidate-list">${d.candidates.map(x=>button(`${esc(x.symbol.name)} · ${esc(x.mechanism)} · ${Math.round(x.score*100)}% feature coverage`,'candidate',`data-id="${enc(x.id)}" aria-pressed="${x.id===candidate?.id}"`,'related')).join('')}</div>${candidate?`<div class="inspector-divider"></div><h3>${esc(candidate.symbol.name)}</h3><p>${esc(candidate.file.path)}:${candidate.symbol.start}</p>${button('Open related machinery','select',`data-id="${enc(candidate.mechanism)}"`,'related')}<p>Candidate · ${esc(candidate.review?.decision||'not reviewed')}</p><h4>Matched facts</h4>${candidate.facts.map(f=>`<details data-focus-key="fact-${esc(f.id||f.start)}"><summary>${esc(f.feature)} · lines ${f.start}–${f.end}</summary><pre class="fact-excerpt">${esc(f.excerpt)}</pre><p class="muted">SHA-256 ${esc(f.sha256)}</p></details>`).join('')}<h4>Missing facts</h4><p>${candidate.missing.map(esc).join(', ')||'No missing structural prerequisites'}</p><h4>Contradictions</h4><p>${candidate.contradictions.map(esc).join(', ')||'None detected by these limited syntax rules; not evidence of absence.'}</p><h4>Unresolved obligations</h4><p>${candidate.unresolved.map(esc).join('; ')}</p>${d.diagnostics?.some(x=>x.file_id===candidate.file.id)?`<details data-focus-key="diagnostics-${enc(candidate.file.id)}"><summary>File syntax diagnostics</summary><ul class="assumptions">${d.diagnostics.filter(x=>x.file_id===candidate.file.id).slice(0,50).map(x=>`<li>${x.start?`Line ${esc(x.start)}: `:''}${esc(x.message)}</li>`).join('')}</ul></details>`:''}<label for="tax-review-note">Review note (session-local, no promotion)</label><textarea id="tax-review-note" rows="3" maxlength="512" ${data.preview?'disabled':''}>${esc(reviewNote??candidate.review?.note??'')}</textarea><div class="review-actions">${['accepted','refined','rejected'].map(id=>button(id,'review',`data-id="${id}" ${data.preview||d.stale||!fresh?'disabled':''}`)).join('')}</div>${data.preview?'<p class="muted">Live review requires BEAM.</p>':''}`:'<p>No candidates for this source selection.</p>'}`:'<p>No trusted source index loaded.</p>';
    const sourceHtml=`<div class="source-tabs">${c.sources.map((x,j)=>button(esc(x.id),'source',`data-id="${j}" aria-pressed="${j===sourceIndex}"`,j===sourceIndex?'selected':'')).join('')}</div><div class="source-meta"><span>${esc(source.path)}:${source.start}–${source.end}</span><small>SHA-256 ${esc(source.sha256)}</small></div><pre class="source-code">${source.excerpt.split('\n').map((line,j)=>`<span><i>${source.start+j}</i>${esc(line)}</span>`).join('')}</pre><p class="muted">Exact bundled excerpt. GitHub link targets the proposed main branch and may not yet exist.</p><a class="source-link" href="${enc(source.url)}" target="_blank" rel="noopener noreferrer">Open proposed GitHub location ↗</a>${button('Find candidates for this source','discover-source','','related')}`;
    const timeline=frames.map((f,j)=>`<button data-action="seek" data-index="${j}" data-event-key="${esc(eventKey(f)||j)}" aria-current="${j===i?'step':'false'}" class="timeline-row ${j===i?'selected':''}"><span class="event-index">${model?String(j).padStart(2,'0'):'#'+f.seq}</span><span class="event-node"><i></i></span><span class="event-label">${esc(f.label)}</span><span class="event-origin">${model?esc(f.provenance):data.preview?'fixture':'observed'}</span></button>`).join('');
    const mainStatus=!fresh?'Connection lost or refreshing · last retained view is stale':data.preview?'Offline preview · no BEAM attached':mode==='model'?'Pure model / curated explanation':o.unavailable?'Journal unavailable':`Journal head ${o.head} · ${o.evicted} globally evicted`;
    patchMarkup(root,`<a class="skip-link" href="#tax-main">Skip to workbench</a><header class="topbar"><a class="brand" href="${data.preview?'#':'/'}" aria-label="Tax home"><img src="${enc(logo)}" alt=""/><span class="wordmark">tax<span> / </span><small>machinery workbench</small></span></a><div class="top-meta"><a href="${data.preview?'atlas.html':'/atlas'}">Atlas ↗</a><span class="rev"><i title="${enc(data.revision)}"></i>${esc(data.revision.slice(0,19))}…</span><span class="connection ${data.preview||!fresh?'offline':''}">${data.preview?'OFFLINE PREVIEW':fresh?'LOCAL BEAM':'DISCONNECTED'}</span><a href="https://github.com/nshkrdotcom/tax" target="_blank" rel="noopener noreferrer">Repository ↗</a></div></header>
      <div class="app-grid"><nav class="sidebar" aria-label="Mechanisms"><div class="nav-heading"><div class="kicker">PROJECT / TAX</div><h2>Mechanisms <small>${data.catalog.length}</small></h2><label class="search"><span>⌕</span><input id="tax-search" aria-label="Search machinery" placeholder="Find machinery…" value="${enc(query)}" autocomplete="off"/></label></div><div class="nav-scroll">${nav||'<p class="muted">No matching machinery.</p>'}</div><div class="nav-footer"><span>◇ model / walkthrough</span><span>● real command · ◎ observe</span><a href="https://github.com/nshkrdotcom/tax" target="_blank" rel="noopener noreferrer">nshkrdotcom/tax ↗</a></div></nav>
      <main class="workspace" id="tax-main" tabindex="-1"><div class="crumb"><span>${esc(c.family)}</span><span>/</span><span>${esc(c.lens)}</span><span class="tag">v${esc(c.version)}</span></div><div class="hero"><div><h1>${esc(c.title)}</h1><p>${esc(c.description)}</p></div><div class="provenance"><span class="status-dot"></span>${origin}</div></div>
      <section class="control-panel"><div class="mode-bar"><div class="segmented" role="group" aria-label="Execution source">${tabs(Object.entries(modeNames),mode,'mode')}</div><div class="run-actions">${c.runtime==='execute'?button('▶ Run real command','run',canRun?'':'disabled title="Runtime unavailable or busy"','primary'):''}${['admission','genserver'].includes(c.id)?button('Pulse shared lab','pulse',canPulse?'':'disabled',''):''}${['journal','liveview'].includes(c.id)?button('Sample actual app','sample',canSample?'':'disabled','primary'):''}</div></div><div class="scenarios"><span class="kicker">SCENARIO</span>${tabs(c.scenarios.map(x=>[x.id,x.title]),s.scenario,'scenario')}</div><p class="scenario-desc">${esc(scenario.description)}</p>${inputEditor}${data.busy?button('Cancel run','cancel',fresh?'':'disabled'): ''}</section>
      <section class="panel diagram-panel"><div class="panel-head"><div><span class="kicker">01 / MACHINERY</span><h2>${esc(c.lens)}</h2></div><div class="graph-actions">${tabs((c.lenses||['graph']).map(id=>[id,({graph:'Graph',sequence:'Sequence',quorum:'Quorum'})[id]]),lens,'lens')}${button('−','zoom-out','aria-label="Zoom out"')}${button(Math.round(zoom*100)+'%','zoom-reset','aria-label="Reset zoom to 100%"')}${button('+','zoom-in','aria-label="Zoom in"')}</div></div><div class="diagram-scroll" tabindex="0" role="region" aria-label="Machinery diagram or lens">${lens==='quorum'&&c.quorum?drawQuorum(c,state,member,origin):lens==='sequence'?drawSequence(c,frames,i,model):drawGraph(c,active,previous,inspected,seen,model,zoom)}</div><div class="legend"><span><i class="dash"></i> Declared edge</span><span><i class="solid"></i> Cursor</span><span><i class="ring"></i> Inspected</span><span class="muted">${model?'Path highlights selected steps; not proof.':'Graph = declared structure; no inferred causal edges.'}</span></div></section>
      <section class="panel playback"><div class="play-head" id="tax-play-head" tabindex="-1"><div><span class="kicker">02 / EXECUTION CURSOR</span><h2>${lostPin?'Pinned event no longer retained':frame?esc(frame.label):'Awaiting observations'}</h2></div><div class="counter">${count&&i>=0?i+1:0}<span> / ${count}</span></div></div><div class="transport">${button('↺','reset',count?'aria-label="First retained step"':'disabled aria-label="First retained step"','square')}${button('←','prev',i>0?'aria-label="Previous step"':'disabled aria-label="Previous step"','square')}${model?button(playing?'Ⅱ Pause':'▶ Play','play',fresh&&!reduced&&count>1?'':'disabled title="Autoplay unavailable or reduced motion requested"','primary'):button('Follow live','follow',follow?'disabled':'','primary')}${button('→','next',i>=0&&i<count-1?'aria-label="Next step"':'disabled aria-label="Next step"','square')}<input id="tax-scrub" aria-label="Execution cursor" type="range" min="0" max="${Math.max(0,count-1)}" value="${Math.max(0,i)}" ${count?'':'disabled'}/><span class="muted keyhint">← / →</span></div><div class="step-note"><span>${esc(mainStatus)}</span><span>${esc(data.status)}</span></div>${lostPin||epochWarning?`<p class="evidence-warning">${lostPin?'Pinned evidence is unavailable; choose another event or Follow live. ':''}${epochWarning?'Collector epoch changed. No continuity across restart.':''}</p>`:''}</section>
      <div class="lower-grid"><section class="panel timeline"><div class="panel-head"><div><span class="kicker">03 / HISTORY</span><h2>${model?'Scenario frames':'Retained observations'}</h2></div><span class="tag">${count} entries</span></div><div class="event-scroll">${timeline||'<p class="empty-small muted">No observations for this selection. Run a command, sample the app, or observe a shared mechanism.</p>'}</div></section><section class="panel state"><div class="panel-head"><div><span class="kicker">04 / STATE &amp; EVIDENCE</span><h2>${model?'State at cursor':'Sampled fields'}</h2></div><span class="tag">${model?'value':'partial'}</span></div><div class="state-content">${values}</div><div class="state-note">${model?'Changed values highlighted relative to the previous frame.':data.preview?'Illustrative fixture fields only.':'Fields are adapter observations; not a reconstructed global state.'}</div></section></div>
      ${manifestView(data.manifest,data.run_observation||o,fresh)}<section class="panel laws"><div class="panel-head"><div><span class="kicker">05 / ASSURANCE</span><h2>Laws &amp; derivation</h2></div><div class="graph-actions"><span class="tag">${c.laws.length} obligations</span>${model&&s.frames.some(f=>f.provenance==='modeled')&&!s.inputs?button('Check bounded model','check',canCheck?'':'disabled'):''}</div></div>${data.check&&model?`<div class="check-result"><b>${esc(data.check.status)}</b> · ${esc(data.check.discovered_states??0)} discovered states · depth ${esc(data.check.depth??0)}<p>${esc(data.check.scope||data.check.reason)}</p>${data.check.path?`<pre>${fmt(data.check.path)}</pre>`:''}</div>`:''}${lawRows}</section>
      </main><aside class="inspector" aria-label="Mechanism inspector"><div class="inspector-header"><div class="kicker">INSPECTOR / ${esc(picked.id)}</div><h2>${esc(picked.title)}</h2><p>${esc(picked.subtitle)}</p>${inspected?button('Return to execution cursor','return','','text-button'):''}</div><div class="inspector-tabs">${tabs([['knowledge','Knowledge'],['source','Source'],['context','Context'],['discovery','Discovery']],tab,'tab')}</div><div class="inspector-content">${tab==='knowledge'?`<div class="inspector-warning">Declared semantics · ${inspected?'inspection is independent of playback':'cursor aligned'}${!model?' · not live proof':''}</div>${tiles}<div class="inspector-divider"></div><div class="kicker">SOURCE ANCHOR</div><button class="anchor" data-action="tab" data-id="source"><code>${esc(getSource(c).path)}:${getSource(c).start}</code><span>↗</span></button>`:tab==='source'?sourceHtml:tab==='discovery'?discoveryHtml:`<div class="kicker">ASSUMPTION ENVELOPE</div><ul class="assumptions">${c.assumptions.map(x=>`<li>${esc(x)}</li>`).join('')}</ul><div class="kicker">ATLAS REALIZATIONS</div><p><a href="${data.preview?'atlas.html#template.'+enc(c.id):'/atlas/templates/template.'+enc(c.id)}">Open declared realizations and source associations ↗</a></p><div class="kicker">RELATED MACHINERY</div>${c.related.map(id=>button(esc(data.catalog.find(x=>x.id===id)?.title||id),'select',`data-id="${enc(id)}"`,'related')).join('')}<div class="kicker">PROVENANCE</div>${!model&&frame?`<div class="source-meta">${esc(frame.run_id||'fixture')} · ${esc(frame.event_id||'no event ID')}<small>Curated anchor: ${esc(frame.source_anchor||'none')} · Collector sequence is not causal order.</small><small>${frame.observed_at_ms?esc(new Date(frame.observed_at_ms).toISOString()):'No timestamp'}</small></div>`:''}<p class="muted">${esc(c.provenance)} · ${esc(c.version)} · ${esc(data.revision)}. No automatic source identification claim.</p>`}</div><div class="inspector-foot">LOCAL BELIEF ≠ GLOBAL TRUTH</div></aside></div>`,!!scrubGesture);
    if(manifestOpen&&root.querySelector('.manifest-body details'))root.querySelector('.manifest-body details').open=true;
    for(const details of root.querySelectorAll('details[data-focus-key]'))if(openDetails.includes(details.dataset.focusKey))details.open=true;
    root.querySelector('.nav-scroll').scrollTop=scroll.nav;root.querySelector('.nav-scroll').scrollLeft=scroll.navX;root.querySelector('.diagram-scroll').scrollLeft=scroll.graph;root.querySelector('.event-scroll').scrollTop=scroll.events;root.querySelector('.inspector-content').scrollTop=scroll.inspector;
    if(!fresh&&!data.preview){
      for(const el of root.querySelectorAll('button,input,textarea'))el.disabled=true;
      for(const el of root.querySelectorAll('.graph-node')){el.setAttribute('aria-disabled','true');el.setAttribute('tabindex','-1');}
    }
    if(focus&&(!root.contains(activeElement)||document.activeElement!==activeElement||activeElement.disabled||activeElement.getAttribute('aria-disabled')==='true')){const candidates=focusables();const exact=candidates.find(x=>focusKey(x)===focus.key);const el=exact&&!exact.disabled&&exact.getAttribute('aria-disabled')!=='true'?exact:root.querySelector('.play-head')||root.querySelector('#tax-main');if(el){if(!el.matches('button,a,input,textarea,summary,[tabindex]'))el.tabIndex=-1;el.focus({preventScroll:true});if(focus.start!=null&&typeof el.setSelectionRange==='function'&&el.type!=='number')el.setSelectionRange(focus.start,focus.end);}}
    announce('tax-announcement',`${fresh?'': 'Disconnected or refreshing. '}${data.status}`);
    announce('tax-evidence-announcement',[o.unavailable?'Journal unavailable.':'',lostPin?'Pinned evidence unavailable.':'',epochWarning?'Collector epoch changed.':'',data.manifest?.observation_gap?'Run observation gap.':''].filter(Boolean).join(' '));
  }
  return {update,reconcile(next){update(next,true);},setConnected(value){connected=value;awaitingFresh=value;if(!value){stop();scrubGesture=null;}render();},destroy(){stop();announcements.remove();root.removeEventListener('click',click);root.removeEventListener('keydown',keydown);root.removeEventListener('input',input);root.removeEventListener('pointerdown',startScrub);window.removeEventListener('pointerup',endScrub);window.removeEventListener('pointercancel',endScrub);window.removeEventListener('blur',endScrub);}};
}
