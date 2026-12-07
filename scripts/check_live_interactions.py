#!/usr/bin/env python3
"""Real dev endpoint: selection, draft and native range drag during heartbeat.

Uses only actual UI controls and DOM observations. Does not inject events or
modify server state. Run with the normal development Phoenix server.
"""
from playwright.sync_api import expect, sync_playwright
from browser_checks import browser_options, launch_chromium


def action(page, name, identifier=None):
    target = f'[data-action={name}]'
    if identifier is not None:
        target += f'[data-id={identifier}]'
    page.locator(target).first.click()


def heartbeat(page):
    # Wait for an actual new retained observation ID, not a fixed delay.
    old = page.locator('.timeline-row').last.get_attribute('data-event-key')
    expect(page.locator('.timeline-row').last).not_to_have_attribute('data-event-key', old, timeout=12000)
    expect(page.locator('.timeline-row').last).to_contain_text('Shared ledger heartbeat')


def main():
    options = browser_options(endpoint=True)
    base_url = options.base_url.rstrip("/")
    with sync_playwright() as p:
        browser = launch_chromium(p, options)
        page = browser.new_page(viewport={'width': 1536, 'height': 1024})
        errors = []
        page.on('pageerror', lambda error: errors.append(str(error)))
        page.goto(base_url + '/mechanisms/admission')
        expect(page.locator('.connection')).to_have_text('LOCAL BEAM')
        action(page, 'mode', 'observe')
        expect(page.locator('.timeline-row').first).to_contain_text('Shared ledger heartbeat', timeout=12000)
        while page.locator('.timeline-row').count() < 4:
            heartbeat(page)
        action(page, 'tab', 'source')
        for selector in ('.source-meta small', '.source-code span'):
            page.evaluate('''selector=>{
              const el=document.querySelector(selector);window.keptNode=el;
              const range=document.createRange();range.selectNodeContents(el);getSelection().removeAllRanges();getSelection().addRange(range);
              window.keptText=getSelection().toString();
            }''', selector)
            heartbeat(page)
            assert page.evaluate('selector=>document.querySelector(selector)===keptNode&&getSelection().toString()===keptText&&keptText.length>0', selector)
        # Preserve native range identity and the initial mapping of indices to IDs.
        scrub = page.locator('#tax-scrub')
        scrub.scroll_into_view_if_needed()
        box = scrub.bounding_box()
        x, y, width = box['x'], box['y'] + box['height'] / 2, box['width']
        page.evaluate("window.slider=document.querySelector('#tax-scrub');window.originalKeys=[...document.querySelectorAll('.timeline-row')].map(el=>el.dataset.eventKey)")
        page.mouse.move(x + width - 8, y)
        page.mouse.down()
        page.mouse.move(x + width * .25, y, steps=5)
        expect(page.locator('[data-action=follow]')).to_be_enabled()
        pinned = page.locator('.timeline-row[aria-current=step]').get_attribute('data-event-key')
        heartbeat(page)
        assert page.evaluate("document.querySelector('#tax-scrub')===slider")
        expect(page.locator('.timeline-row[aria-current=step]')).to_have_attribute('data-event-key', pinned)
        page.mouse.move(x + width * .75, y, steps=5)
        chosen = page.locator('.timeline-row[aria-current=step]').get_attribute('data-event-key')
        assert chosen != pinned and page.evaluate('id=>originalKeys.includes(id)', chosen)
        page.mouse.up()
        expect(page.locator('.timeline-row[aria-current=step]')).to_have_attribute('data-event-key', chosen)
        action(page, 'follow')
        expect(page.locator('.timeline-row').last).to_have_attribute('aria-current', 'step')
        page.locator('.input-editor summary').click()
        schedule = page.locator('#tax-schedule')
        schedule.fill('acquire E')
        schedule.evaluate('el=>{el.focus();el.setSelectionRange(2,5);window.editor=el;}')
        heartbeat(page)
        assert page.evaluate('document.activeElement===editor && editor.selectionStart===2 && editor.selectionEnd===5')
        expect(schedule).to_have_value('acquire E')
        action(page, 'configure')
        expect(schedule).to_have_attribute('aria-invalid', 'true')
        expect(page.locator('#tax-input-error')).to_be_visible()
        heartbeat(page)
        expect(schedule).to_have_value('acquire E')
        schedule.fill('acquire A')
        action(page, 'configure')
        expect(page.locator('#tax-input-error')).to_have_count(0)
        expect(page.locator('.counter')).to_have_text('1 / 2')
        action(page, 'next')
        expect(page.locator('.counter')).to_have_text('2 / 2')
        action(page, 'run')
        expect(page.locator('.manifest .tag')).to_have_text('completed')
        run = page.locator('.manifest-body > p > code').first.inner_text()
        action(page, 'mode', 'model')
        action(page, 'select', 'admission')
        expect(page.locator('.counter')).to_have_text('2 / 2')
        expect(page.locator('.manifest-body > p > code').first).to_have_text(run)
        action(page, 'select', 'raft')
        expect(page).to_have_url(base_url + '/mechanisms/raft')
        expect(page.locator('.manifest')).to_have_count(0)
        assert not errors, errors
        browser.close()
    print('Real heartbeat interaction gates passed: selection, native drag, draft, validation, same-card preservation and navigation.')


if __name__ == '__main__':
    main()
