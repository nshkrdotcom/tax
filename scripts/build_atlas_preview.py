#!/usr/bin/env python3
"""Direct-file atlas using the identical browser renderer and declared-only frame."""
import json
import re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
d=json.loads((ROOT/'priv/catalog/atlas.json').read_text())
modules=[]
for filename in ('dom.mjs','entry.mjs'):
    js=(ROOT/'assets/js/atlas'/filename).read_text()
    js=re.sub(r'^import .*?;\n','',js,flags=re.M).replace('export function ','function ')
    modules.append(js)
css=(ROOT/'assets/css/app.css').read_text()
payload=dict(descriptor=d,context=dict(mode='fixture',route='app',lens='architecture'),source=dict(repository=None,revision=None,files={}),frame=dict(mode='fixture',provenance='declared',instances={},events=[],metrics=[],quality=dict(status='Offline topology only; no runtime observations or mutation controls.')))
encoded=json.dumps(payload,ensure_ascii=False,separators=(',',':')).replace('</','<\\/')
html='<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Tax / Atlas offline preview</title><style>'+css+'</style></head><body><div id="tax-atlas"></div><script>'+ '\n'.join(modules)+'\nconst atlas=mountAtlas(document.getElementById("tax-atlas"),()=>{},true);\natlas.update('+encoded+');</script></body></html>'
(ROOT/'preview/atlas.html').write_text(html)
print('Atlas preview:',len(html.encode()),'bytes; declared only')
