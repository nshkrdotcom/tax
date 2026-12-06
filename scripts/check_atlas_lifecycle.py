#!/usr/bin/env python3
"""Host-owned fixture: actual same-VM probes, stale command, capture restart."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
from playwright.sync_api import expect, sync_playwright
from check_live_lifecycle import Fixture
from check_atlas_live import controller, reset, scenario, export, URL

ROOT = Path(__file__).resolve().parents[1]


class AtlasFixture(Fixture):
    def __init__(self, log, storage):
        self.log, self.offset = log, 0
        self.proc = subprocess.Popen(
            ['mix', 'run', '--no-start', '--no-halt', 'scripts/atlas_live_fixture.exs'],
            cwd=ROOT, env={**os.environ, 'MIX_ENV': 'dev', 'TAX_LAB': '1', 'TAX_ATLAS_QC_STORAGE': storage},
            stdin=subprocess.PIPE, stdout=log, stderr=log, text=True)

    def status(self):
        return json.loads(self.control('STATUS', 'TAX_STATUS ').split(' ', 1)[1])

    def until(self, predicate, timeout=15):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            value = self.status()
            if predicate(value):
                return value
            time.sleep(.1)
        raise AssertionError(f'Independent probe did not converge: {value}')


def exercise(fixture, browser):
    c1, c2 = browser.new_context(accept_downloads=True), browser.new_context(accept_downloads=True)
    first, second = controller(c1.new_page()), controller(c2.new_page())
    reset(first)
    scenario(first, 'S01')
    before = fixture.until(lambda s: s['store'] and s['store']['commit_count'] == 1 and s['pool']['held_count'] == 0)
    assert before['runs']['active'] == 1
    fixture.control('SAVE', 'TAX_SAVED')
    # Client lifetime is not run lifetime.
    c1.close(); c2.close()
    after = fixture.status()
    assert after['controller']['run_id'] == before['controller']['run_id']
    assert after['store'] == before['store'] and after['pool'] == before['pool']
    c3 = browser.new_context(accept_downloads=True)
    page = controller(c3.new_page())
    old = export(page)
    page.get_by_role('button', name='First', exact=True).click()
    fixture.control('RESTART_CAPTURE', 'TAX_CAPTURE_STOPPED')
    recovered = fixture.until(lambda s: s['capture'] and s['capture']['run_id'] == old['run_id'] and s['capture']['epoch'] != old['epoch'])
    assert recovered['capture']['discontinuity']
    assert recovered['store'] == before['store']
    expect(page.locator('.atlas-context')).to_contain_text('Historical position unavailable', timeout=15000)
    page.goto(URL)
    reset(page)
    assert fixture.control('STALE', 'TAX_STALE ') == 'TAX_STALE {:error, :stale_context}'
    new = fixture.status()
    assert new['controller']['run_id'] != old['run_id']
    assert new['pool']['held_count'] == 0 and new['store']['commit_count'] == 0
    assert new['runs']['active'] == 1 and not new['channel']['held']
    reset(page, 'synced-file')
    scenario(page, 'S07')
    stored = fixture.status()
    assert stored['store']['commit_count'] == 1 and stored['store']['write_gate'] == 'open'
    c3.close()


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(prefix='tax-atlas-qc-') as storage, tempfile.TemporaryFile(mode='w+b') as log:
        fixture = AtlasFixture(log, storage)
        try:
            fixture.wait('TAX_FIXTURE_READY', 30)
            with sync_playwright() as p:
                browser = p.chromium.launch(executable_path=os.environ.get('TAX_CHROMIUM', '/usr/bin/chromium'))
                try:
                    exercise(fixture, browser)
                finally:
                    browser.close()
        except BaseException:
            log.seek(0)
            print(log.read().decode(errors='replace'))
            raise
        finally:
            fixture.close()
    print('Atlas lifecycle gate passed against isolated actual owners.')
