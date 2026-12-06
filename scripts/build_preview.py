#!/usr/bin/env python3
"""Bundle the exact same renderer in a no-network, file://-friendly UX preview."""
import argparse
import json,base64,re
from pathlib import Path
r=Path(__file__).resolve().parents[1]
doc=json.loads((r/'priv/catalog/machinery.json').read_text())
catalog=doc['mechanisms']
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--frames',type=Path,default=r/'preview/frames.json')
parser.add_argument('--output',type=Path,default=r/'preview/index.html')
args=parser.parse_args()
if not args.frames.is_file():
    parser.error("Missing BEAM reducer export; run python3 scripts/regenerate.py on the locked toolchain")
export=json.loads(args.frames.read_text())
assert export['schema_version']=='1.0.0' and export['catalog_revision']==doc['revision'], 'stale model frame export'
frames=export['frames']
assert set(frames)=={c['id'] for c in catalog}
for card in catalog:
    assert set(frames[card['id']])=={s['id'] for s in card['scenarios']}
    for scenario in card['scenarios']:
        rows=frames[card['id']][scenario['id']]
        assert len(rows)==len(scenario['actions'])+1
        for row in rows:
            assert row['provenance']=='illustrative' and row['laws']=={} and row['causal_parents']==[]
            assert row['node'] is None or row['node'] in {n['id'] for n in card['nodes']}
            assert isinstance(row['label'],str) and isinstance(row['state'],dict)
discovery=json.loads((r/'priv/catalog/discovery.json').read_text())
files={x['id']:x for x in discovery['files']};symbols={x['id']:x for x in discovery['symbols']};facts={x['id']:x for x in discovery['facts']}
for candidate in discovery['candidates']:
    candidate['symbol']=symbols[candidate['symbol_id']];candidate['file']=files[candidate['symbol']['file_id']];candidate['facts']=[facts[x] for x in candidate['matched']];candidate['review']=None
discovery={k:discovery[k] for k in ['revision','catalog_revision','parser','candidates','diagnostics']};discovery['stale']=discovery['catalog_revision']!=doc['revision']
js=(r/'assets/js/workbench.mjs').read_text().replace('export function mountWorkbench','function mountWorkbench')
css=(r/'assets/css/app.css').read_text()
logo='data:image/svg+xml;base64,'+base64.b64encode((r/'assets/tax.svg').read_bytes()).decode()
boot=r'''
const cards = CATALOG;
const discovery = DISCOVERY;
const summaries = cards.map(({id,title,family,description,runtime,lens})=>({id,title,family,description,runtime,lens}));
const modelFrames = FRAME_DATA;
function makeFrames(card, scenario){return modelFrames[card.id][scenario.id];}
let card=cards.find(c=>c.id==='admission'),scenario=card.scenarios[0],mode='model',cursor=3;
function data(){const frames=makeFrames(card,scenario);return {catalog:summaries,session:{card,scenario:scenario.id,frames,cursor},mode,run:null,busy:false,status:'Fixture playback · not runtime evidence',observation:{epoch:null,head:0,evicted:0,events:[]},revision:REVISION,discovery,preview:true};}
const ui=mountWorkbench(document.getElementById('tax-workbench'),p=>{
  if(p.action==='select'&&p.id!==card.id){card=cards.find(c=>c.id===p.id)||card;scenario=card.scenarios[0];cursor=0;mode='model';}
  if(p.action==='scenario'&&p.id!==scenario.id){scenario=card.scenarios.find(s=>s.id===p.id)||scenario;cursor=0;mode='model';}
  if(p.action==='seek')cursor=Math.max(0,Math.min(makeFrames(card,scenario).length-1,p.index));
  if(p.action==='mode')mode=p.mode;
  ui.update(data());
},LOGO);
ui.update(data());
'''
embedded={'CATALOG':catalog,'LOGO':logo,'DISCOVERY':discovery,'REVISION':doc['revision'],'FRAME_DATA':frames}
boot=re.sub(r'\b(?:CATALOG|LOGO|DISCOVERY|REVISION|FRAME_DATA)\b',lambda m:json.dumps(embedded[m[0]],ensure_ascii=False,sort_keys=True).replace('</','<\\/'),boot)
html=f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Tax / offline interaction preview</title><style>{css}</style></head><body><div id="tax-workbench"></div><script>{js}\n{boot}</script></body></html>'''
args.output.write_text(html)
print('Preview generated:',len(html.encode()),'bytes')
