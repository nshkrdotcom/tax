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
const readable = v => v===null?'null':typeof v==='object'?JSON.stringify(v):String(v);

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
    return `<g class="edge ${on?'active':visited?'visited':''} ${e.kind==='ownership'?'ownership':''}"><title>${esc(e.label)}</title><path class="edge-base" d="${path}" marker-end="url(#arrow-${on?'active':'idle'})"/>${on?`<path class="edge-flow" d="${path}"/>`:''}<g class="edge-label"><rect x="${tx-tw/2}" y="${ty-10}" width="${tw}" height="18" rx="5"/><text x="${tx}" y="${ty+2.5}" text-anchor="middle">${esc(e.label)}</text></g></g>`;
  }).join('');
  const nodes=card.nodes.map(n=>{
    const on=n.id===active, picked=n.id===inspected, passed=seen.includes(n.id);
    return `<g class="graph-node ${esc(n.tone)} ${on?'active':''} ${picked?'inspected':''} ${passed?'visited':''}" tabindex="0" role="button" aria-label="Inspect ${esc(n.title)}" data-action="inspect" data-id="${enc(n.id)}" transform="translate(${n.x-w/2} ${n.y-h/2})"><title>${esc(n.title)} · ${esc(n.subtitle)}</title><rect class="node-frame" x="0" y="0" width="${w}" height="${h}" rx="11"/><rect class="inspection-ring" x="-5" y="-5" width="${w+10}" height="${h+10}" rx="14"/><circle class="node-dot" cx="13" cy="14" r="3"/><text class="node-caption" x="23" y="18">${on?'CURSOR':picked?'INSPECTED':passed?'VISITED':'STATE'}</text><text class="node-title" x="13" y="38">${esc(n.title)}</text><text class="node-sub" x="13" y="54">${esc(n.subtitle)}</text></g>`;
  }).join('');
  return `<svg class="machinery" style="width:${zoom*100}%" viewBox="0 0 780 325" role="group" aria-label="${esc(card.title)} diagram"><defs><pattern id="grid" width="20" height="20" patternUnits="userSpaceOnUse"><path d="M20 0H0V20" fill="none" stroke="#69788c" stroke-opacity=".13" stroke-width=".65"/></pattern><marker id="arrow-idle" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="5" markerHeight="5" orient="auto-start-reverse"><path d="M1 1L9 5L1 9" fill="none" stroke="#68758a" stroke-width="1.4"/></marker><marker id="arrow-active" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse"><path d="M1 1L9 5L1 9" fill="none" stroke="#a9b9fb" stroke-width="1.4"/></marker></defs><rect x="0" y="0" width="780" height="325" fill="url(#grid)"/><rect x="10" y="12" width="760" height="299" rx="12" class="boundary"/><text x="25" y="30" class="lane-label">${esc(card.lens.toUpperCase())} / CURATED SEMANTICS</text>${edges}${nodes}</svg>`;
}

export function mountWorkbench(root, dispatch, logo='/assets/tax.svg') {
  let data=null, query='', inspected=null, tab='knowledge', sourceIndex=0, zoom=1, playing=false, timer=null, evidenceSeq=null, follow=true, lastKey='', waiting=false, connected=true;
  const send=(action,extra={})=>{if(connected)dispatch({action,...extra});};
  const stop=()=>{playing=false;clearInterval(timer);timer=null;};
  const seek=i=>{if(!data)return;if(data.mode==='model'){send('seek',{index:i});}else{const ev=data.observation.events[i];evidenceSeq=ev?.seq??null;follow=false;render();}};
  function togglePlay(){if(!connected||data.mode!=='model')return;if(playing){stop();render();return;}if(data.session.cursor>=data.session.frames.length-1){send('seek',{index:0});}playing=true;timer=setInterval(()=>{if(!data||data.mode!=='model'||data.session.cursor>=data.session.frames.length-1){stop();render();return;}if(!waiting){waiting=true;send('seek',{index:data.session.cursor+1});}},850);render();}
  function handle(action, el){
    const id=el.dataset.id;
    switch(action){
      case 'select':stop();send('select',{id});break;
      case 'scenario':stop();send('scenario',{id});break;
      case 'mode':stop();follow=true;evidenceSeq=null;send('mode',{mode:id});break;
      case 'run':stop();follow=true;send('run');break;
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
      case 'follow':follow=true;evidenceSeq=null;render();break;
    }
  }
  function currentIndex(){if(data.mode==='model')return data.session.cursor;const events=data.observation.events;return follow?events.length-1:Math.max(0,events.findIndex(e=>e.seq===evidenceSeq));}
  const click=e=>{const el=e.target.closest('[data-action]');if(el&&!el.disabled&&root.contains(el))handle(el.dataset.action,el);};
  const keydown=e=>{if(e.target.matches('input,textarea,select,button,a'))return;const el=e.target.closest('[data-action]');if(el&&(e.key==='Enter'||e.key===' ')){e.preventDefault();handle(el.dataset.action,el);return;}if(e.key==='ArrowRight'||e.key==='ArrowLeft'){e.preventDefault();stop();seek(Math.max(0,Math.min((data.mode==='model'?data.session.frames.length:data.observation.events.length)-1,currentIndex()+(e.key==='ArrowRight'?1:-1))));}};
  const input=e=>{if(e.target.id==='tax-search'){query=e.target.value;render();}if(e.target.id==='tax-scrub'){stop();seek(Number(e.target.value));}};
  root.addEventListener('click',click);root.addEventListener('keydown',keydown);root.addEventListener('input',input);
  function update(next){
    const key=`${next.session.card.id}/${next.session.scenario}/${next.mode}/${next.run||''}/${next.observation.epoch||''}`;
    if(key!==lastKey){inspected=null;sourceIndex=0;evidenceSeq=null;follow=true;zoom=1;lastKey=key;}
    data=next;waiting=false;render();
  }
  function render(){
    if(!data)return;
    const {session:s,mode,observation:o}=data,c=s.card,model=mode==='model',events=o.events||[],i=currentIndex();
    const frames=model?s.frames:events;
    const frame=frames[i]||null, active=frame?.node||null, previous=frames[i-1]?.node||null;
    const picked=c.nodes.find(n=>n.id===(inspected||active))||c.nodes.find(n=>n.id===c.initial);
    const seen=frames.slice(0,i+1).map(f=>f.node).filter(Boolean);
    const scenario=c.scenarios.find(x=>x.id===s.scenario)||c.scenarios[0];
    const source=c.sources[sourceIndex]||getSource(c);
    const count=frames.length;
    const canRun=connected&&c.runtime==='execute'&&!data.busy&&!data.preview;
    const canCheck=connected&&model&&!data.preview&&!data.check&&s.frames.some(f=>f.provenance==='modeled');
    const canSample=connected&&['journal','liveview'].includes(c.id)&&!data.preview;
    const canPulse=connected&&['admission','genserver'].includes(c.id)&&!data.busy&&!data.preview;
    const origin=data.preview?'OFFLINE FIXTURE':model?(frame?.provenance==='modeled'?'EXECUTABLE MODEL':'CURATED WALKTHROUGH'):'OBSERVED / PARTIAL';
    const activeElement=document.activeElement;
    const focus=activeElement&&root.contains(activeElement)?{id:activeElement.id,action:activeElement.dataset.action,value:activeElement.dataset.id,index:activeElement.dataset.index,caret:activeElement.selectionStart}:null;
    const openLaws=[...root.querySelectorAll('details.law[open]')].map(x=>x.querySelector('.law-id')?.textContent);
    const scroll={nav:root.querySelector('.nav-scroll')?.scrollTop||0,graph:root.querySelector('.diagram-scroll')?.scrollLeft||0,events:root.querySelector('.event-scroll')?.scrollTop||0};
    const q=query.trim().toLowerCase();
    const filtered=data.catalog.filter(x=>[x.title,x.family,x.description,x.id].join(' ').toLowerCase().includes(q));
    const nav=familyOrder.map(f=>{const items=filtered.filter(x=>x.family===f);return items.length?`<div class="nav-group"><div class="nav-label">${icon(f)} <span>${esc(f)}</span><small>${items.length}</small></div>${items.map(x=>`<button class="nav-item ${x.id===c.id?'current':''}" data-action="select" data-id="${enc(x.id)}" ${x.id===c.id?'aria-current="page"':''}><span class="nav-mark"></span><span>${esc(x.title)}</span><small title="${esc(x.runtime)}">${x.runtime==='execute'?'●':x.runtime==='observe'?'◎':'◇'}</small></button>`).join('')}</div>`:''}).join('');
    const lawRows=c.laws.map(l=>{const v=model&&!data.preview?frame?.laws?.[l.id]:undefined;const status=v===true?'Holds at step':v===false?'Violated':'Not evaluated';return `<details class="law" ${openLaws.includes(l.id)?'open':''}><summary><span class="law-id">${esc(l.id)}</span><b>${esc(l.title)}</b><span class="law-status ${v===true?'holds':v===false?'violated':''}">${status}</span></summary><div class="law-body"><div class="formula">${esc(l.formula)}</div><h4>Assumptions</h4><ul>${l.assumptions.map(x=>`<li>${esc(x)}</li>`).join('')}</ul><h4>Derivation sketch</h4><ol>${l.derivation.map(x=>`<li>${esc(x)}</li>`).join('')}</ol><p>${esc(l.scope)}</p></div></details>`}).join('');
    const state=frame?(model?frame.state:frame.fields)||{}:{};
    const before=frames[i-1]?(model?frames[i-1].state:frames[i-1].fields)||{}:{};
    const keys=Object.keys(state);
    const values=keys.length?keys.map(k=>`<div class="state-row"><span>${esc(k)}</span><code class="${JSON.stringify(state[k])!==JSON.stringify(before[k])?'changed':''}">${esc(readable(state[k]))}</code></div>`).join(''):`<p class="muted empty-small">${model?'No executable state in this walkthrough.':'No observed fields at this cursor.'}</p>`;
    const tiles=[['LOCAL OBSERVATION',picked.observation],['WHAT IS ESTABLISHED',picked.known],['WHAT REMAINS UNKNOWN',picked.unknown],['PROTOCOL ACTION',picked.action]].map(([k,v],idx)=>`<div class="tile ${idx===2?'uncertain':''}"><h3>${esc(k)}</h3><p>${esc(v)}</p></div>`).join('');
    const sourceHtml=`<div class="source-tabs">${c.sources.map((x,j)=>button(esc(x.id),'source',`data-id="${j}"`,j===sourceIndex?'selected':'')).join('')}</div><div class="source-meta"><span>${esc(source.path)}:${source.start}–${source.end}</span><small>SHA-256 ${esc(source.sha256.slice(0,12))}…</small></div><pre class="source-code">${source.excerpt.split('\n').map((line,j)=>`<span><i>${source.start+j}</i>${esc(line)}</span>`).join('')}</pre><p class="muted">Exact bundled excerpt. GitHub link targets the proposed main branch and may not yet exist.</p><a class="source-link" href="${enc(source.url)}" target="_blank" rel="noopener noreferrer">Open proposed GitHub location ↗</a>`;
    const timeline=frames.map((f,j)=>`<button data-action="seek" data-index="${j}" class="timeline-row ${j===i?'selected':''}"><span class="event-index">${model?String(j).padStart(2,'0'):'#'+f.seq}</span><span class="event-node"><i></i></span><span class="event-label">${esc(f.label)}</span><span class="event-origin">${model?esc(f.provenance):data.preview?'fixture':'observed'}</span></button>`).join('');
    const mainStatus=!connected?'Connection lost · last retained view is stale':data.preview?'Offline preview · no BEAM attached':mode==='model'?'Pure model / curated explanation':o.unavailable?'Journal unavailable':`Journal head ${o.head} · ${o.evicted} globally evicted`;
    root.innerHTML=`<header class="topbar"><a class="brand" href="${data.preview?'#':'/'}" aria-label="Tax home"><img src="${enc(logo)}" alt=""/><span class="wordmark">tax<span> / </span><small>machinery workbench</small></span></a><div class="top-meta"><span class="rev"><i></i>${esc(data.revision)}</span><span class="connection ${data.preview||!connected?'offline':''}">${data.preview?'OFFLINE PREVIEW':connected?'LOCAL BEAM':'DISCONNECTED'}</span><a href="https://github.com/nshkrdotcom/tax" target="_blank" rel="noopener noreferrer">Repository ↗</a></div></header>
      <div class="app-grid"><aside class="sidebar"><div class="nav-heading"><div class="kicker">PROJECT / TAX</div><h2>Mechanisms <small>${data.catalog.length}</small></h2><label class="search"><span>⌕</span><input id="tax-search" aria-label="Search machinery" placeholder="Find machinery…" value="${enc(query)}" autocomplete="off"/></label></div><div class="nav-scroll">${nav||'<p class="muted">No matching machinery.</p>'}</div><div class="nav-footer"><span>◇ model / walkthrough</span><span>● real command · ◎ observe</span><a href="https://github.com/nshkrdotcom/tax" target="_blank" rel="noopener noreferrer">nshkrdotcom/tax ↗</a></div></aside>
      <main class="workspace"><div class="crumb"><span>${esc(c.family)}</span><span>/</span><span>${esc(c.lens)}</span><span class="tag">v${esc(c.version)}</span></div><div class="hero"><div><h1>${esc(c.title)}</h1><p>${esc(c.description)}</p></div><div class="provenance"><span class="status-dot"></span>${origin}</div></div>
      <section class="control-panel"><div class="mode-bar"><div class="segmented" role="group" aria-label="Execution source">${tabs(Object.entries(modeNames),mode,'mode')}</div><div class="run-actions">${c.runtime==='execute'?button('▶ Run real command','run',canRun?'':'disabled title="Runtime unavailable or busy"','primary'):''}${['admission','genserver'].includes(c.id)?button('Pulse shared lab','pulse',canPulse?'':'disabled',''):''}${['journal','liveview'].includes(c.id)?button('Sample actual app','sample',canSample?'':'disabled','primary'):''}</div></div><div class="scenarios"><span class="kicker">SCENARIO</span>${tabs(c.scenarios.map(x=>[x.id,x.title]),s.scenario,'scenario')}</div><p class="scenario-desc">${esc(scenario.description)}</p></section>
      <section class="panel diagram-panel"><div class="panel-head"><div><span class="kicker">01 / MACHINERY</span><h2>${esc(c.lens)}</h2></div><div class="graph-actions">${button('−','zoom-out','aria-label="Zoom out"')}${button(Math.round(zoom*100)+'%','zoom-out','aria-label="Reset toward 100%"')}${button('+','zoom-in','aria-label="Zoom in"')}</div></div><div class="diagram-scroll" tabindex="0">${drawGraph(c,active,previous,inspected,seen,model,zoom)}</div><div class="legend"><span><i class="dash"></i> Declared edge</span><span><i class="solid"></i> Cursor</span><span><i class="ring"></i> Inspected</span><span class="muted">${model?'Path highlights selected steps; not proof.':'Live graph = declared structure; no inferred causal edges.'}</span></div></section>
      <section class="panel playback"><div class="play-head"><div><span class="kicker">02 / EXECUTION CURSOR</span><h2>${frame?esc(frame.label):'Awaiting observations'}</h2></div><div class="counter">${count?i+1:0}<span> / ${count}</span></div></div><div class="transport">${button('↺','reset',count?'':'disabled','square')}${button('←','prev',i>0?'':'disabled','square')}${model?button(playing?'Ⅱ Pause':'▶ Play','play',connected&&count>1?'':'disabled','primary'):button('Follow live','follow',follow?'disabled':'','primary')}${button('→','next',i<count-1?'':'disabled','square')}<input id="tax-scrub" aria-label="Execution cursor" type="range" min="0" max="${Math.max(0,count-1)}" value="${Math.max(0,i)}" ${count?'':'disabled'}/><span class="muted keyhint">← / →</span></div><div class="step-note"><span>${esc(mainStatus)}</span><span>${esc(data.status)}</span></div></section>
      <div class="lower-grid"><section class="panel timeline"><div class="panel-head"><div><span class="kicker">03 / HISTORY</span><h2>${model?'Scenario frames':'Retained observations'}</h2></div><span class="tag">${count} entries</span></div><div class="event-scroll">${timeline||'<p class="empty-small muted">No observations for this selection. Run a command, sample the app, or observe a shared mechanism.</p>'}</div></section><section class="panel state"><div class="panel-head"><div><span class="kicker">04 / STATE &amp; EVIDENCE</span><h2>${model?'State at cursor':'Sampled fields'}</h2></div><span class="tag">${model?'value':'partial'}</span></div><div class="state-content">${values}</div><div class="state-note">${model?'Changed values highlighted relative to the previous frame.':data.preview?'Illustrative fixture fields only.':'Fields are adapter observations; not a reconstructed global state.'}</div></section></div>
      <section class="panel laws"><div class="panel-head"><div><span class="kicker">05 / ASSURANCE</span><h2>Laws &amp; derivation</h2></div><div class="graph-actions"><span class="tag">${c.laws.length} obligations</span>${model&&s.frames.some(f=>f.provenance==='modeled')?button('Check bounded model','check',canCheck?'':'disabled'):''}</div></div>${data.check&&model?`<div class="check-result"><b>${esc(data.check.status)}</b> · ${esc(data.check.discovered_states??0)} discovered states · depth ${esc(data.check.depth??0)}<p>${esc(data.check.scope||data.check.reason)}</p>${data.check.path?`<pre>${fmt(data.check.path)}</pre>`:''}</div>`:''}${lawRows}</section>
      </main><aside class="inspector"><div class="inspector-header"><div class="kicker">INSPECTOR / ${esc(picked.id)}</div><h2>${esc(picked.title)}</h2><p>${esc(picked.subtitle)}</p>${inspected?button('Return to execution cursor','return','','text-button'):''}</div><div class="inspector-tabs">${tabs([['knowledge','Knowledge'],['source','Source'],['context','Context']],tab,'tab')}</div><div class="inspector-content">${tab==='knowledge'?`<div class="inspector-warning">Declared semantics · ${inspected?'inspection is independent of playback':'cursor aligned'}${!model?' · not live proof':''}</div>${tiles}<div class="inspector-divider"></div><div class="kicker">SOURCE ANCHOR</div><button class="anchor" data-action="tab" data-id="source"><code>${esc(getSource(c).path)}:${getSource(c).start}</code><span>↗</span></button>`:tab==='source'?sourceHtml:`<div class="kicker">ASSUMPTION ENVELOPE</div><ul class="assumptions">${c.assumptions.map(x=>`<li>${esc(x)}</li>`).join('')}</ul><div class="kicker">RELATED MACHINERY</div>${c.related.map(id=>button(esc(data.catalog.find(x=>x.id===id)?.title||id),'select',`data-id="${enc(id)}"`,'related')).join('')}<div class="kicker">PROVENANCE</div>${!model&&frame?`<div class="source-meta">${esc(frame.run_id||'fixture')} · ${esc(frame.event_id||'no event ID')}<small>Curated anchor: ${esc(frame.source_anchor||'none')} · Collector sequence is not causal order.</small><small>${frame.observed_at_ms?esc(new Date(frame.observed_at_ms).toISOString()):'No timestamp'}</small></div>`:''}<p class="muted">${esc(c.provenance)} · ${esc(c.version)} · ${esc(data.revision)}. No automatic source identification claim.</p>`}</div><div class="inspector-foot">LOCAL BELIEF ≠ GLOBAL TRUTH</div></aside></div>`;
    root.querySelector('.nav-scroll').scrollTop=scroll.nav;root.querySelector('.diagram-scroll').scrollLeft=scroll.graph;root.querySelector('.event-scroll').scrollTop=scroll.events;
    if(focus){const candidates=[...root.querySelectorAll('[data-action],input')];const el=focus.id?root.querySelector('#'+focus.id):candidates.find(x=>x.dataset.action===focus.action&&x.dataset.id===focus.value&&x.dataset.index===focus.index);if(el&&!el.disabled){el.focus({preventScroll:true});if(el.id==='tax-search'&&focus.caret!=null)el.setSelectionRange(focus.caret,focus.caret);}}
  }
  return {update,setConnected(value){connected=value;if(!value)stop();render();},destroy(){stop();root.removeEventListener('click',click);root.removeEventListener('keydown',keydown);root.removeEventListener('input',input);}};
}
