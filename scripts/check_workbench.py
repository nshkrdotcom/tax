#!/usr/bin/env python3
"""Offline interaction regression; synthetic evidence is explicitly not a live test."""
import os
from pathlib import Path
from playwright.sync_api import expect, sync_playwright
ROOT=Path(__file__).resolve().parents[1]

with sync_playwright() as p:
    browser=p.chromium.launch(executable_path=os.environ.get('TAX_CHROMIUM'))
    page=browser.new_page(viewport={'width':390,'height':844},reduced_motion='reduce')
    errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
    if os.environ.get('TAX_PREVIEW_CONTENT') == '1':
        print('Content fallback only; file navigation is not verified.')
        html=(ROOT/'preview/index.html').read_text()
        if os.environ.get('TAX_SOURCE_RENDERER') == '1':
            print('Synthetic renderer-only test using existing preview fixture boot; not model parity.')
            start=html.index('<script>')+len('<script>')
            end=html.index('\nconst cards = ',start)
            renderer=(ROOT/'assets/js/workbench.mjs').read_text().replace('export function mountWorkbench','function mountWorkbench')
            html=html[:start]+renderer+html[end:]
        page.set_content(html)
    else:
        page.goto((ROOT/'preview/index.html').as_uri())
    page.wait_for_selector('.graph-node')
    page.add_style_tag(content='html {font-size:200% !important}')
    for id in ['admission','core','genserver','delivery','task','supervisor','registry','pubsub','journal','liveview','fence','raft','two-phase','paxos']:
        page.locator(f'.nav-item[data-id={id}]').click()
        expect(page.locator('[data-action=play]')).to_be_disabled()
        assert page.evaluate('document.documentElement.scrollWidth <= innerWidth+1'), id+' graph overflow'
        node=page.locator('.graph-node').last;node.focus();node.press('Enter')
        expect(page.locator('.inspector-header h2')).to_have_text(node.locator('.node-title').text_content())
        expect(node).to_be_focused()
        expect(node).to_have_attribute('aria-pressed','true')
        page.locator('[data-action=lens][data-id=sequence]').click()
        expect(page.locator('.sequence-view')).to_be_visible()
        assert page.evaluate('document.documentElement.scrollWidth <= innerWidth+1'), id+' sequence overflow'
        if id in ['raft','paxos']:
            page.locator('[data-action=lens][data-id=quorum]').click()
            expect(page.locator('.quorum-view tbody tr')).to_have_count(3)
            prior=page.locator('.counter').inner_text()
            page.locator('[data-action=member][data-id=B]').click()
            expect(page.locator('.member-inspector')).to_contain_text('Selected member B')
            assert page.locator('.counter').inner_text()==prior
            assert page.evaluate('document.documentElement.scrollWidth <= innerWidth+1'), id+' quorum overflow'
    page.locator('.nav-item[data-id=admission]').click()
    page.locator('[data-action=tab][data-id=discovery]').click()
    expect(page.locator('.inspector-content')).to_contain_text('candidate',ignore_case=True)
    page.locator('[data-action=tab][data-id=source]').click()
    page.locator('[data-action=discover-source]').click()
    expect(page.locator('.inspector-content')).to_contain_text('candidate',ignore_case=True)
    # Drive the actual renderer with controlled fixture event IDs. Never connect
    # to a BEAM, and never treat these fixtures as runtime observations.
    page.evaluate('''() => {
      window.fixtureState={...data(),preview:false,mode:'observe',run:null};
      window.fixtureEvent=(epoch,seq)=>({node:'held',label:`Fixture ${epoch} ${seq}`,fields:{capacity:2,held:['A']},seq,event_id:`${epoch}:${seq}`,journal_epoch:epoch,run_id:'fixture',mechanism:'admission',causal_parents:[],missing_parents:[]});
      window.replaceFixture=(epoch,events,unavailable=false)=>{fixtureState={...fixtureState,observation:{epoch,head:events.at(-1)?.seq||0,retained:events.length,evicted:0,events,unavailable}};ui.update(fixtureState);};
      replaceFixture('one',[fixtureEvent('one',1),fixtureEvent('one',2)]);
    }''')
    page.locator('.timeline-row[data-index="0"]').click()
    expect(page.locator('.timeline-row[data-index="0"]')).to_have_attribute('aria-current','step')
    expect(page.locator('.play-head h2')).to_have_text('Fixture one 1')
    page.evaluate("replaceFixture('one',[fixtureEvent('one',2)])")
    expect(page.locator('.play-head h2')).to_have_text('Pinned event no longer retained')
    expect(page.locator('.graph-node.active')).to_have_count(0)
    expect(page.locator('#tax-evidence-announcement')).to_contain_text('Pinned evidence unavailable')
    expect(page.locator('#tax-play-head')).to_be_focused()
    page.evaluate('replaceFixture(null,[],true)')
    expect(page.locator('.step-note')).to_contain_text('Journal unavailable')
    page.evaluate("replaceFixture('two',[fixtureEvent('two',1)])")
    expect(page.locator('.play-head h2')).to_have_text('Pinned event no longer retained')
    expect(page.locator('.evidence-warning').first).to_contain_text('epoch',ignore_case=True)
    page.locator('[data-action=follow]').click()
    expect(page.locator('.play-head h2')).to_have_text('Fixture two 1')
    page.evaluate('ui.setConnected(false)')
    expect(page.locator('.provenance')).to_contain_text('STALE')
    expect(page.locator('[data-action=run]')).to_be_disabled()
    expect(page.locator('.nav-item').first).to_be_disabled()
    page.evaluate('ui.setConnected(true)')
    expect(page.locator('.provenance')).to_contain_text('STALE')
    page.evaluate('ui.update(fixtureState)')
    expect(page.locator('.provenance')).to_contain_text('STALE')
    page.evaluate('ui.reconcile(fixtureState)')
    expect(page.locator('.provenance')).to_contain_text('OBSERVED')
    assert not errors,errors
    assert page.locator('.brand img').evaluate('img => img.complete && img.naturalWidth > 0')
    browser.close()
print('Extended offline smoke passed: 14 cards, 200% mobile text, reduced motion, keyboard, lenses, discovery, pinned eviction/restart/unavailable and reconnect freshness fixtures.')
