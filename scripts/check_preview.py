#!/usr/bin/env python3
"""Optional local browser smoke test. pip install playwright; use Chromium."""
from pathlib import Path
from playwright.sync_api import sync_playwright
from browser_checks import browser_options, launch_chromium
root=Path(__file__).resolve().parents[1]
options = browser_options()
with sync_playwright() as p:
    browser=launch_chromium(p, options)
    page=browser.new_page(viewport={'width':1536,'height':1024},device_scale_factor=1)
    errors=[]; page.on('pageerror',lambda e:errors.append(str(e)))
    page.set_content((root/'preview/index.html').read_text()); page.wait_for_selector('.graph-node')
    assert page.locator('h1').inner_text()=='Bounded admission'
    assert page.locator('.graph-node.active .node-title').text_content()=='Capacity reached'
    page.screenshot(path='/tmp/tax-desktop.png',full_page=True)
    page.locator('[data-action=next]').click(); assert page.locator('.play-head h2').inner_text()=='Release is idempotent'
    page.locator('.graph-node[data-id=denied]').click(); assert page.locator('.inspector-header h2').inner_text()=='Capacity reached'
    assert page.locator('.graph-node.active .node-title').text_content()=='Released'
    page.locator('[data-action=return]').click(); assert page.locator('.inspector-header h2').inner_text()=='Released'
    page.locator('[data-action=tab][data-id=source]').first.click(); assert 'lib/tax/core/admission.ex' in page.locator('.source-meta').inner_text()
    page.locator('[data-action=source]').nth(1).click(); assert 'ledger.ex' in page.locator('.source-meta').inner_text()
    page.locator('.law summary').first.click(); assert page.locator('.law[open]').count()==1
    page.locator('[data-action=scenario][data-id=identity]').click(); assert page.locator('.counter').inner_text().strip()=='1 / 5'
    page.locator('#tax-search').fill('raft'); assert page.locator('.nav-item').count()==1
    page.locator('.nav-item').click(); assert page.locator('h1').inner_text()=='Raft / election safety'
    page.locator('[data-action=next]').click(); assert page.locator('.play-head h2').inner_text()=='Higher term starts; old authority ends'
    page.locator('[data-action=mode][data-id=observe]').click(); assert 'Awaiting observations' in page.locator('.play-head h2').inner_text()
    page.locator('[data-action=mode][data-id=model]').click(); page.locator('#tax-search').fill('')
    for id in ['core','genserver','delivery','task','supervisor','registry','pubsub','journal','liveview','fence','raft','two-phase','paxos','admission']:
        page.locator(f'.nav-item[data-id="{id}"]').click(); assert page.locator('.graph-node').count()>=3
    page.set_viewport_size({'width':390,'height':844}); page.screenshot(path='/tmp/tax-mobile.png',full_page=True)
    assert page.evaluate('document.documentElement.scrollWidth <= window.innerWidth+1'), 'mobile page overflows'
    assert not errors,errors
    browser.close()
print('Browser smoke passed: 14 cards, navigation, scenario, cursor, independent inspection, source, laws, observe mode and mobile width.')
