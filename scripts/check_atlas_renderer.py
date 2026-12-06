#!/usr/bin/env python3
"""Current atlas source renderer, synthetic frames only (never a live gate)."""
import json
import os
import re
from pathlib import Path
from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[1]
D = json.loads((ROOT / 'priv/catalog/atlas.json').read_text())


def main():
    js = '\n'.join(re.sub(r'^import .*?;\n', '', (ROOT / 'assets/js/atlas' / f).read_text(), flags=re.M).replace('export function ', 'function ') for f in ('dom.mjs', 'entry.mjs'))
    css = (ROOT / 'assets/css/app.css').read_text()
    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=os.environ.get('TAX_CHROMIUM', '/usr/bin/chromium'))
        page = browser.new_page(viewport={'width': 1024, 'height': 900}, reduced_motion='reduce')
        errors = []
        page.on('pageerror', lambda e: errors.append(str(e)))
        page.set_content(f'<style>{css}</style><div id="tax-atlas"></div>')
        page.add_script_tag(content=js + '''
          // Content-only browser policy: deterministic synthetic command ID.
          // Actual secure loopback crypto.randomUUID is a host gate.
          if (!crypto.randomUUID) Object.defineProperty(crypto, 'randomUUID', {value:()=>'synthetic-command-id'});
          let payload;
          window.intents=[];
          window.atlas=mountAtlas(document.getElementById('tax-atlas'),(intent, reply)=>{window.intents.push(intent);reply({ok:true,message:'Synthetic acknowledgement'});});
          window.updateFrame=(changes)=>{payload.frame={...payload.frame,...changes};atlas.update(payload);};
          window.newRoute=(route)=>{payload.context={...payload.context,route};atlas.update(payload);};
        ''')
        page.evaluate('''d=>{
          const frame=structuredClone(d.fixture_frames[0]);
          frame.mode='live'; frame.provenance='illustrative'; frame.context={...frame.context,vm_id:'synthetic-vm',descriptor_revision:d.descriptor_revision,stream_id:'synthetic-stream'};
          frame.instances['lab.controller'].state={run_id:frame.context.run_id,readiness:'ready',commands:[],jobs:{}};
          payload={descriptor:d,context:{mode:'live',route:'lab.authority',lens:'architecture'},source:{},frame}; atlas.update(payload);
        }''', D)
        form = page.locator('#atlas-command-form')
        form.locator('[name=job_id]').fill('synthetic-job')
        form.locator('[name=worker_id]').select_option('b')
        page.evaluate('updateFrame({frame_seq:1,frame_id:"synthetic:1"})')
        expect(form.locator('[name=job_id]')).to_have_value('synthetic-job')
        form.locator('[type=submit]').click()
        request = page.evaluate('intents[0].request')
        assert request['expected_worker_incarnation_id'] == 'fixture-lab.worker-b'
        assert request['expected_context']['run_id'] == 'fixture-run'
        assert request['args'] == {'job_id': 'synthetic-job', 'worker_id': 'b'}
        form.locator('[name=job_id]').fill('old-draft')
        page.evaluate('''()=>updateFrame({frame_seq:2,frame_id:'synthetic:2',context:{...payload.frame.context,run_id:'synthetic-new'}})''')
        expect(form.locator('[name=job_id]')).to_have_value('')
        expect(page.locator('#atlas-controls [role=status]')).to_contain_text('previous draft discarded')
        page.evaluate('atlas.setConnected(false)')
        expect(form.locator('[type=submit]')).to_be_disabled()
        page.evaluate('atlas.setConnected(true)')
        assert page.evaluate('intents.length') == 1
        page.evaluate('''()=>{payload.context.mode='replay';payload.frame.mode='replay';atlas.update(payload)}''')
        expect(form.locator('[type=submit]')).to_be_disabled()
        assert not errors, errors
        browser.close()
    print('Synthetic atlas renderer: stable draft, secondary identity, stale draft discard, disconnect/replay gating, no automatic resend.')


if __name__ == '__main__':
    main()
