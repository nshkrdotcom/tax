#!/usr/bin/env python3
"""Browser interaction regressions against current renderer with synthetic data.

No live claims and no generated model frames are made by this test. The real
heartbeat counterpart is check_live_interactions.py.
"""
import json
from pathlib import Path
from playwright.sync_api import expect, sync_playwright
from browser_checks import browser_options, launch_chromium

ROOT = Path(__file__).resolve().parents[1]


def main():
    options = browser_options()
    catalog = json.loads((ROOT / 'priv/catalog/machinery.json').read_text())
    card = next(c for c in catalog['mechanisms'] if c['id'] == 'admission')
    renderer = (ROOT / 'assets/js/workbench.mjs').read_text().replace('export function mountWorkbench', 'function mountWorkbench')
    css = (ROOT / 'assets/css/app.css').read_text()
    with sync_playwright() as p:
        browser = launch_chromium(p, options)
        page = browser.new_page(viewport={'width': 1536, 'height': 1024}, reduced_motion='reduce')
        errors = []
        page.on('pageerror', lambda error: errors.append(str(error)))
        page.set_content(f'<style>{css}</style><div id="tax-workbench"></div>')
        page.add_script_tag(content=renderer + '\n' + '''
          const fixtureEvent=(seq)=>({node:'held',label:`Synthetic fixture ${seq}`,fields:{capacity:2,held:['A']},seq,event_id:`fixture:${seq}`,journal_epoch:'fixture',run_id:'fixture',mechanism:'admission',causal_parents:[],missing_parents:[]});
          let fixture;
          const ui=mountWorkbench(document.getElementById('tax-workbench'), p=>{window.lastIntent=p;});
          window.pushFixture=(patch)=>{fixture={...fixture,...patch};ui.update(fixture);};
        ''')
        page.evaluate('''([cards,card,revision])=>{
          fixture={catalog:cards,session:{card,scenario:card.scenarios[0].id,frames:[{node:card.initial,label:'Synthetic initial',state:{},laws:{},provenance:'illustrative'}],cursor:0},mode:'observe',run:null,busy:false,status:'Synthetic renderer test',observation:{epoch:'fixture',events:[1,2,3].map(fixtureEvent),head:3,retained:3,evicted:0},revision,preview:false,session_id:'synthetic'};
          ui.update(fixture);
        }''', [catalog['mechanisms'], card, catalog['revision']])
        page.locator('[data-action=tab][data-id=source]').first.click()
        page.evaluate('''()=>{
          window.selectedNode=document.querySelector('.source-meta small').firstChild;
          const range=document.createRange();range.selectNodeContents(selectedNode);getSelection().removeAllRanges();getSelection().addRange(range);
          window.selectedText=getSelection().toString();
          window.excerptNode=document.querySelector('.source-code span').lastChild;
        }''')
        page.evaluate("pushFixture({observation:{...fixture.observation,events:[1,2,3,4].map(fixtureEvent),head:4}})")
        assert page.evaluate("getSelection().toString()===selectedText && document.querySelector('.source-meta small').firstChild===selectedNode")
        assert page.evaluate("document.querySelector('.source-code span').lastChild===excerptNode")
        page.evaluate('''()=>{
          const range=document.createRange();range.selectNodeContents(excerptNode);getSelection().removeAllRanges();getSelection().addRange(range);window.selectedText=getSelection().toString();
        }''')
        page.evaluate("pushFixture({observation:{...fixture.observation,events:[1,2,3,4,5].map(fixtureEvent),head:5}})")
        assert page.evaluate('getSelection().toString()===selectedText && selectedText.length>0')
        scrub = page.locator('#tax-scrub')
        scrub.scroll_into_view_if_needed()
        box = scrub.bounding_box()
        page.evaluate("window.slider=document.querySelector('#tax-scrub')")
        x, y = box['x'], box['y'] + box['height'] / 2
        page.mouse.move(x + box['width'] - 8, y)
        page.mouse.down()
        page.mouse.move(x + box['width'] * .25, y, steps=5)
        expect(page.locator('.play-head h2')).to_have_text('Synthetic fixture 2')
        page.evaluate("pushFixture({observation:{...fixture.observation,events:[2,3,4,5,6].map(fixtureEvent),head:6,evicted:1}})")
        assert page.evaluate("document.querySelector('#tax-scrub')===slider")
        expect(page.locator('.play-head h2')).to_have_text('Synthetic fixture 2')
        page.mouse.move(x + box['width'] * .75, y, steps=5)
        expect(page.locator('.play-head h2')).to_have_text('Synthetic fixture 4')
        page.mouse.up()
        expect(scrub).to_have_value('2')
        expect(page.locator('[data-action=follow]')).to_be_enabled()
        page.locator('[data-action=follow]').click()
        expect(page.locator('.play-head h2')).to_have_text('Synthetic fixture 6')
        # Draft survives poll/status, rejection and focus/selection are preserved.
        page.locator('.input-editor summary').click()
        schedule = page.locator('#tax-schedule')
        schedule.fill('acquire E')
        schedule.evaluate("el=>{el.focus();el.setSelectionRange(2,5);window.editor=el;}")
        page.evaluate("pushFixture({status:'Unrelated status',input_validation:{status:'rejected',attempt:1,message:'Invalid schedule'}})")
        expect(schedule).to_be_focused()
        expect(schedule).to_have_value('acquire E')
        assert page.evaluate('editor===document.activeElement && editor.selectionStart===2 && editor.selectionEnd===5')
        expect(schedule).to_have_attribute('aria-invalid', 'true')
        expect(page.locator('#tax-input-error')).to_contain_text('Invalid schedule')
        page.evaluate("pushFixture({status:'Capacity message unrelated to validation'})")
        expect(page.locator('#tax-input-error')).to_contain_text('Invalid schedule')
        schedule.fill('acquire A')
        page.evaluate("pushFixture({session:{...fixture.session,inputs:{capacity:1,actions:[{op:'acquire',key:'A'}]}},input_validation:{status:'accepted',attempt:2},status:'Capacity is not a validation signal'})")
        expect(schedule).to_have_value('acquire A')
        expect(page.locator('#tax-input-error')).to_have_count(0)
        expect(schedule).not_to_have_attribute('aria-invalid', 'true')
        page.evaluate('ui.setConnected(false)')
        expect(scrub).to_be_disabled()
        expect(page.locator('[data-action=run]')).to_be_disabled()
        page.evaluate('ui.setConnected(true); ui.update(fixture)')
        expect(scrub).to_be_disabled()
        page.evaluate('ui.reconcile(fixture)')
        expect(scrub).to_be_enabled()
        page.set_viewport_size({'width':390,'height':844})
        page.add_style_tag(content='html {font-size:200% !important}')
        assert page.evaluate('document.documentElement.scrollWidth <= innerWidth+1')
        assert not errors, errors
        browser.close()
    print('Current renderer synthetic gates passed: selection, pointer drag across eviction, pin/follow, draft, validation and reconnect.')


if __name__ == '__main__':
    main()
