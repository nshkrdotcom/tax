#!/usr/bin/env python3
"""Bundle the exact same renderer in a no-network, file://-friendly UX preview."""
import json,base64
from pathlib import Path
r=Path(__file__).resolve().parents[1]
doc=json.loads((r/'priv/catalog/machinery.json').read_text())
catalog=doc['mechanisms']
discovery=json.loads((r/'priv/catalog/discovery.json').read_text())
files={x['id']:x for x in discovery['files']};symbols={x['id']:x for x in discovery['symbols']};facts={x['id']:x for x in discovery['facts']}
for candidate in discovery['candidates']:
    candidate['symbol']=symbols[candidate['symbol_id']];candidate['file']=files[candidate['symbol']['file_id']];candidate['facts']=[facts[x] for x in candidate['matched']];candidate['review']=None
discovery={k:discovery[k] for k in ['revision','catalog_revision','candidates','diagnostics']};discovery['stale']=discovery['catalog_revision']!=doc['revision']
js=(r/'assets/js/workbench.mjs').read_text().replace('export function mountWorkbench','function mountWorkbench')
css=(r/'assets/css/app.css').read_text()
logo='data:image/svg+xml;base64,'+base64.b64encode((r/'assets/tax.svg').read_bytes()).decode()
boot=r'''
const cards = CATALOG;
const discovery = DISCOVERY;
const summaries = cards.map(({id,title,family,description,runtime,lens})=>({id,title,family,description,runtime,lens}));
function makeFrames(card, scenario){
  const frames=[{node:card.initial,label:'Initial state',state:{},laws:{},provenance:'illustrative'}];
  let held=[],phase='ready',term=0,votes={},leaders={},epoch=1,effects={},ballot=0,promises={},accepted={},quorum=[],proposal=null,chosen=[];
  if(['admission','genserver'].includes(card.id))frames[0].state={capacity:2,held:[]};
  if(card.id==='delivery')frames[0].state={phase:'ready',attempts:0,evidence:'none'};
  if(card.id==='raft')frames[0].state={term:0,votes:{},leaders:{}};
  if(card.id==='paxos')frames[0].state={ballot,promises:{},accepted:{},proposal,chosen:[]};
  for(const a of scenario.actions){
    let state={};
    if(['admission','genserver'].includes(card.id)){
      if(a.op==='acquire'&&!held.includes(a.key)&&held.length<2)held=[...held,a.key];
      if(a.op==='release')held=held.filter(k=>k!==a.key);
      state={capacity:2,held:[...held]};
    }
    if(card.id==='delivery'){phase=a.preview_node;state={phase,attempts:phase==='ready'?0:1,evidence:phase==='done'?'committed':'none'};}
    if(card.id==='raft'){
      if(a.op==='term'){term++;votes={};}
      if(a.op==='candidate'&&!votes[a.id])votes[a.id]=a.id;
      if(a.op==='vote'&&!votes[a.from])votes[a.from]=a.to;
      if(a.preview_node==='leader')leaders={...leaders,[term]:[a.to]};
      state={term,votes:{...votes},leaders:{...leaders}};
    }
    if(card.id==='paxos'){
      if(a.op==='prepare'){ballot=a.ballot;quorum=a.quorum;const prior=quorum.map(m=>accepted[m]).filter(Boolean).sort((x,y)=>y.ballot-x.ballot)[0];proposal=prior?.value||a.value;promises={...promises,...Object.fromEntries(quorum.map(m=>[m,ballot]))};}
      if(a.op==='accept'){accepted={...accepted,...Object.fromEntries(quorum.map(m=>[m,{ballot,value:proposal}]))};chosen=[...new Set([...chosen,proposal])];}
      state={ballot,promises:{...promises},accepted:{...accepted},proposal,chosen:[...chosen]};
    }
    if(card.id==='fence'){if(a.op==='advance')epoch++;if(a.preview_node==='committed')effects={...effects,[a.key]:a.payload};state={epoch,effects:{...effects},commit_count:Object.keys(effects).length};}
    frames.push({node:a.preview_node||a.node,label:a.preview_label||a.label,state,laws:{},provenance:'illustrative'});
  }
  return frames;
}
let card=cards.find(c=>c.id==='admission'),scenario=card.scenarios[0],mode='model',cursor=3;
function data(){const frames=makeFrames(card,scenario);return {catalog:summaries,session:{card,scenario:scenario.id,frames,cursor},mode,run:null,busy:false,status:'Fixture playback · not runtime evidence',observation:{epoch:null,head:0,evicted:0,events:[]},revision:REVISION,discovery,preview:true};}
const ui=mountWorkbench(document.getElementById('tax-workbench'),p=>{
  if(p.action==='select'){card=cards.find(c=>c.id===p.id)||card;scenario=card.scenarios[0];cursor=0;mode='model';}
  if(p.action==='scenario'){scenario=card.scenarios.find(s=>s.id===p.id)||scenario;cursor=0;mode='model';}
  if(p.action==='seek')cursor=Math.max(0,Math.min(makeFrames(card,scenario).length-1,p.index));
  if(p.action==='mode')mode=p.mode;
  ui.update(data());
},LOGO);
ui.update(data());
'''
boot=boot.replace('CATALOG',json.dumps(catalog,ensure_ascii=False).replace('</','<\\/')).replace('LOGO',json.dumps(logo)).replace('DISCOVERY',json.dumps(discovery,ensure_ascii=False).replace('</','<\\/')).replace('REVISION',json.dumps(doc['revision']))
html=f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Tax / offline interaction preview</title><style>{css}</style></head><body><div id="tax-workbench"></div><script>{js}\n{boot}</script></body></html>'''
(r/'preview/index.html').write_text(html)
print('Preview generated:',len(html.encode()),'bytes')
