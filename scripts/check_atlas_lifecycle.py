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


class SampleTraffic:
    """Relay the actual server socket, optionally delaying one view's sample pushes."""

    def __init__(self, page):
        self.frames = []
        self.delayed = []
        self.exports = []
        self.commands = 0
        self.hold = False
        page.route_web_socket('**/live/websocket*', self.connect)

    def connect(self, client):
        server = client.connect_to_server()

        def outgoing(raw):
            message = json.loads(raw) if isinstance(raw, str) else []
            if len(message) == 5 and message[3] == 'event':
                event = message[4]
                if event.get('event') == 'atlas' and event.get('value', {}).get('action') == 'atlas_command':
                    self.commands += 1
            server.send(raw)

        def incoming(raw):
            message = json.loads(raw) if isinstance(raw, str) else []
            if len(message) == 5:
                payload = message[4]
                size = len(raw.encode())
                response = payload.get('response', {}).get('diff', {}).get('r', {})
                if isinstance(response, dict) and response.get('capture', {}).get('capture'):
                    self.exports.append(size)
                for event, data in payload.get('e', []):
                    if event == 'atlas:state' and data.get('frame'):
                        self.frames.append((data['frame'], size))
                        if self.hold:
                            self.delayed.append((client, raw))
                            return
            client.send(raw)

        client.on_message(outgoing)
        server.on_message(incoming)

    def resume(self):
        self.hold = False
        for client, message in self.delayed:
            client.send(message)
        self.delayed.clear()


def await_browser(page, predicate, timeout=15):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        # Pump browser events while waiting for real socket traffic.
        page.wait_for_timeout(50)
    raise AssertionError('Expected live traffic did not arrive')


def exercise_sample_delivery(fixture, first, fast, slow):
    before = fixture.status()
    slow.hold = True
    await_browser(first, lambda: slow.delayed)
    fast_start = len(fast.frames)
    await_browser(first, lambda: len(fast.frames) >= fast_start + 2, timeout=5)
    assert len(slow.delayed) == 1, 'Slow view received a second push without rearming'
    slow_start = len(slow.frames)
    slow.resume()
    await_browser(first, lambda: len(slow.frames) > slow_start)

    old_stream = fast.frames[-1][0]['context']['stream_id']
    command_count = fast.commands + slow.commands
    assert command_count >= 2, 'Command traffic was not observed'
    fixture.control('RESTART_SAMPLER', 'TAX_SAMPLER_STOPPED')
    await_browser(first, lambda: fast.frames[-1][0]['context']['stream_id'] != old_stream)
    new_stream = fast.frames[-1][0]['context']['stream_id']
    await_browser(first, lambda: slow.frames[-1][0]['context']['stream_id'] == new_stream)
    assert fast.commands + slow.commands == command_count, 'Refresh resent a mutation'

    after = fixture.status()
    assert after['journal_head'] == before['journal_head']
    assert (after['capture']['run_id'], after['capture']['epoch'], after['capture']['head']) == (
        before['capture']['run_id'], before['capture']['epoch'], before['capture']['head'])
    assert after['store'] == before['store'] and after['pool'] == before['pool']
    frames = fast.frames + slow.frames
    durations = [f['quality']['collection_duration_ms'] for f, _ in frames]
    ages = [f['quality']['oldest_sample_age_ms'] for f, _ in frames]
    print(f'Observed {len(frames)} sample pushes; max WebSocket message bytes '
          f'{max(size for _, size in frames)}, collection {max(durations)} ms, '
          f'oldest sampled owner {max(ages)} ms')
    print('Delayed view consumed one credit; both recovered from sampler replacement without mutation or journal/capture feedback.')


def exercise(fixture, browser):
    c1, c2 = browser.new_context(accept_downloads=True), browser.new_context(accept_downloads=True)
    first, second = c1.new_page(), c2.new_page()
    fast, slow = SampleTraffic(first), SampleTraffic(second)
    controller(first)
    controller(second)
    reset(first)
    scenario(first, 'S01')
    before = fixture.until(lambda s: s['store'] and s['store']['commit_count'] == 1 and s['pool']['held_count'] == 0)
    assert before['runs']['active'] == 1
    exercise_sample_delivery(fixture, first, fast, slow)
    export(second)
    assert slow.exports
    print(f'Capture export WebSocket message bytes: {slow.exports[-1]}')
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
