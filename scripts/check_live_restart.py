#!/usr/bin/env python3
"""Real journal lifecycle gate. Launch isolated dev server via local stdin controls."""
import os,subprocess,tempfile,time
from pathlib import Path
from playwright.sync_api import expect,sync_playwright
from browser_checks import LOOPBACK_URL, browser_options, launch_chromium
ROOT=Path(__file__).resolve().parents[1]
URL=LOOPBACK_URL + '/mechanisms/admission'
options = browser_options()
with tempfile.TemporaryFile() as log:
    server=subprocess.Popen(['mix','run','--no-start','--no-halt','scripts/live_fixture.exs'],cwd=ROOT,env={**os.environ,'MIX_ENV':'dev'},stdin=subprocess.PIPE,stdout=log,stderr=log,text=True)
    def control(word):
        server.stdin.write(word+'\n');server.stdin.flush()
    try:
        deadline=time.monotonic()+45
        while time.monotonic()<deadline:
            if server.poll() is not None:raise RuntimeError('Fixture exited before readiness')
            log.seek(0)
            if b'TAX_FIXTURE_READY' in log.read():break
            time.sleep(.2)
        else:raise RuntimeError('Fixture readiness timeout')
        with sync_playwright() as p:
            browser=launch_chromium(p, options)
            page=browser.new_page();page.goto(URL)
            expect(page.locator('.connection')).to_have_text('LOCAL BEAM')
            page.locator('[data-action=run]').click()
            expect(page.locator('.manifest .tag')).to_have_text('completed')
            page.locator('.timeline-row').first.click()
            assert 'Pinned' not in page.locator('.play-head h2').inner_text()
            control('STOP')
            expect(page.locator('.step-note')).to_contain_text('Journal unavailable',timeout=10000)
            expect(page.locator('.play-head h2')).to_have_text('Pinned event no longer retained')
            expect(page.locator('.graph-node.active')).to_have_count(0)
            expect(page.locator('.manifest')).to_contain_text('Observation gap')
            control('START')
            expect(page.locator('.step-note')).not_to_contain_text('Journal unavailable',timeout=10000)
            expect(page.locator('.play-head h2')).to_have_text('Pinned event no longer retained')
            expect(page.locator('.evidence-warning').first).to_contain_text('epoch',ignore_case=True)
            page.locator('[data-action=run]').click()
            expect(page.locator('.manifest .tag')).to_have_text('completed')
            expect(page.locator('.timeline-row').first).to_be_visible()
            browser.close()
        print('Real restart smoke passed: completed run pin, unavailable, replacement epoch, gap and new run.')
    except BaseException:
        log.seek(0);print(log.read().decode(errors='replace')[-12000:]);raise
    finally:
        if server.poll() is None:
            try:control('QUIT');server.wait(timeout=5)
            except (OSError,subprocess.TimeoutExpired):server.terminate();server.wait(timeout=5)
