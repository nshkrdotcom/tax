#!/usr/bin/env python3
"""Real Phoenix active-run gate: local stdin only, no injected browser payloads."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
from playwright.sync_api import expect, sync_playwright
from browser_checks import LOOPBACK_URL, browser_options, launch_chromium
from evidence_store import store, get

ROOT = Path(__file__).resolve().parents[1]
URL = LOOPBACK_URL


class Fixture:
    def __init__(self, log):
        self.log = log
        self.offset = 0
        self.proc = subprocess.Popen(
            ['mix', 'run', '--no-start', '--no-halt', 'scripts/live_fixture.exs'],
            cwd=ROOT, env={**os.environ, 'MIX_ENV': 'dev'},
            stdin=subprocess.PIPE, stdout=log, stderr=log, text=True,
        )

    def wait(self, prefix, timeout=15):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if self.proc.poll() is not None:
                raise RuntimeError('fixture exited')
            lines = os.pread(self.log.fileno(), 1024 * 1024, self.offset).splitlines(keepends=True)
            for raw in lines:
                if not raw.endswith(b'\n'):
                    break
                self.offset += len(raw)
                line = raw.decode(errors='replace')
                if line.startswith(prefix):
                    return line.strip()
            time.sleep(.05)
        raise AssertionError(f'fixture did not report {prefix}')

    def control(self, command, prefix):
        self.proc.stdin.write(command + '\n')
        self.proc.stdin.flush()
        return self.wait(prefix)

    def clean(self, timeout=5):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            state = json.loads(self.control('STATUS', 'TAX_STATUS ').split(' ', 1)[1])
            if not state['alive'] and state['children'] == 0:
                return
            time.sleep(.05)
        raise AssertionError(f'run worker or supervisor children leaked: {state}')

    def close(self):
        if self.proc.poll() is None:
            try:
                self.proc.stdin.write('QUIT\n')
                self.proc.stdin.flush()
                self.proc.wait(timeout=5)
            except (OSError, subprocess.TimeoutExpired):
                self.proc.kill()
                self.proc.wait(timeout=5)


def action(page, name, identifier=None):
    locator = f'[data-action="{name}"]'
    if identifier is not None:
        locator += f'[data-id="{identifier}"]'
    page.locator(locator).first.click()


def terminal(page, status):
    expect(page.locator('.manifest .tag')).to_have_text(status, timeout=15000)
    expect(page.locator('[data-action=cancel]')).to_have_count(0)
    expect(page.locator('[data-action=run]')).to_be_enabled()


def start(fixture, page):
    fixture.control('ARM admission', 'TAX_ARMED admission')
    action(page, 'run')
    barrier = fixture.wait('TAX_BARRIER ').split()
    expect(page.locator('.manifest .tag')).to_have_text('running')
    expect(page.locator('[data-action=cancel]')).to_be_enabled()
    expect(page.locator('[data-action=run]')).to_be_disabled()
    expect(page.locator('.timeline-row').first).to_be_visible(timeout=4000)
    assert barrier[1] in page.locator('.manifest').inner_text()
    return barrier[1:]


def new_run(fixture, page):
    previous = page.locator('.manifest-body > p > code').first
    old = previous.inner_text() if previous.count() else None
    action(page, 'run')
    if old:
        expect(previous).not_to_have_text(old)
    terminal(page, 'completed')
    fixture.clean()


def export(page, directory, run_id, status, gap):
    with page.expect_download() as download:
        action(page, 'export')
    path = directory / f'{run_id}.json'
    download.value.save_as(path)
    bundle = json.loads(path.read_text())
    m = bundle['manifest']
    assert (m['run_id'], m['status'], m['observation_gap']) == (run_id, status, gap)
    archive = directory / 'archive'
    store(archive, bundle)
    assert get(archive, run_id)['bundle'] == bundle
    try:
        store(archive, bundle)
    except FileExistsError:
        pass
    else:
        raise AssertionError('duplicate export import accepted')
    return bundle


def main():
    options = browser_options()
    with tempfile.TemporaryFile() as log, tempfile.TemporaryDirectory() as tmp:
        fixture = Fixture(log)
        try:
            fixture.wait('TAX_FIXTURE_READY', 60)
            with sync_playwright() as p:
                browser = launch_chromium(p, options)
                page = browser.new_page(accept_downloads=True)
                errors = []
                page.on('pageerror', lambda e: errors.append(str(e)))
                sockets = []
                held_replies = []
                hold_refresh = False

                def route_socket(route):
                    server = route.connect_to_server()
                    sockets.append(route)
                    refresh_refs = set()

                    def decode(message):
                        try:
                            value = json.loads(message)
                            return value if isinstance(value, list) and len(value) == 5 else None
                        except (ValueError, TypeError):
                            return None

                    def outgoing(message):
                        wire = decode(message)
                        if wire and wire[3] == 'event' and isinstance(wire[4], dict):
                            if isinstance(wire[4].get('value'), dict) and wire[4]['value'].get('action') == 'refresh':
                                refresh_refs.add(wire[1])
                        server.send(message)

                    def incoming(message):
                        wire = decode(message)
                        if hold_refresh and wire and wire[3] == 'phx_reply' and wire[1] in refresh_refs:
                            held_replies.append((route, message))
                        else:
                            route.send(message)

                    route.on_message(outgoing)
                    server.on_message(incoming)

                page.route_web_socket('**/live/websocket*', route_socket)
                page.goto(URL + '/mechanisms/admission')
                expect(page.locator('.connection')).to_have_text('LOCAL BEAM')
                directory = Path(tmp)

                # Cancel and export the partial retained observation window.
                run, _ = start(fixture, page)
                action(page, 'select', 'admission')
                expect(page.locator('.manifest .tag')).to_have_text('running')
                expect(page.locator('.manifest-body > p > code').first).to_have_text(run)
                expect(page.locator('[data-action=cancel]')).to_be_enabled()
                action(page, 'cancel')
                terminal(page, 'cancelled')
                expect(page.locator('.step-note')).to_contain_text('external effects not inferred')
                fixture.clean()
                export(page, directory, run, 'cancelled', True)
                new_run(fixture, page)

                # Deadline with an actual worker held at the journal barrier.
                run, _ = start(fixture, page)
                terminal(page, 'failed')
                expect(page.locator('.step-note')).to_contain_text('deadline exceeded')
                fixture.clean()
                export(page, directory, run, 'failed', True)
                new_run(fixture, page)

                # Journal replacement while active, retain the actual epoch pin.
                run, event = start(fixture, page)
                page.locator('.timeline-row').first.click()
                fixture.control('STOP', 'TAX_STOP: :ok')
                expect(page.locator('.step-note')).to_contain_text('Journal unavailable')
                expect(page.locator('.play-head h2')).to_have_text('Pinned event no longer retained')
                expect(page.locator('.manifest')).to_contain_text('Observation gap')
                fixture.control('START', 'TAX_START: {:ok,')
                expect(page.locator('.step-note')).not_to_contain_text('Journal unavailable')
                fixture.control('RELEASE', 'TAX_RELEASED')
                terminal(page, 'completed')
                expect(page.locator('.play-head h2')).to_have_text('Pinned event no longer retained')
                bundle = export(page, directory, run, 'completed', True)
                assert bundle['observation']['epoch'] != event.split(':')[0]
                assert all(e['event_id'] != event for e in bundle['observation']['events'])
                action(page, 'lens', 'sequence')
                expect(page.locator('.sequence-view')).to_contain_text('not retained at append')
                action(page, 'follow')
                expect(page.locator('.play-head h2')).not_to_have_text('Pinned event no longer retained')
                fixture.clean()
                new_run(fixture, page)

                # Eviction in a single epoch latches a gap even after follow.
                run, event = start(fixture, page)
                page.locator('.timeline-row').first.click()
                fixture.control('EVICT', 'TAX_EVICTED')
                expect(page.locator('.play-head h2')).to_have_text('Pinned event no longer retained')
                expect(page.locator('.manifest')).to_contain_text('Observation gap')
                fixture.control('RELEASE', 'TAX_RELEASED')
                terminal(page, 'completed')
                action(page, 'follow')
                bundle = export(page, directory, run, 'completed', True)
                assert bundle['observation']['epoch'] == event.split(':')[0]
                fixture.clean()

                # Scenario/card replacement discards old ownership, not just the DOM.
                for switch in ('scenario', 'select'):
                    start(fixture, page)
                    action(page, switch, 'identity' if switch == 'scenario' else 'raft')
                    expect(page.locator('.manifest')).to_have_count(0)
                    expect(page.locator('.play-head h2')).to_have_text('Initial state')
                    fixture.clean()
                    if switch == 'select':
                        expect(page).to_have_url(URL + '/mechanisms/raft')
                        action(page, 'select', 'admission')
                    new_run(fixture, page)

                # Supervisor capacity error produces one final failure and allows recovery.
                fixture.control('SATURATE', 'TAX_SATURATED')
                action(page, 'run')
                terminal(page, 'failed')
                expect(page.locator('.step-note')).to_contain_text('capacity unavailable')
                fixture.control('DRAIN', 'TAX_DRAINED')
                fixture.clean()
                new_run(fixture, page)

                # Socket loss: a surviving view may still own the run; a remount
                # must not display the old busy slot. Never infer cancellation
                # solely from a disconnect. Explicitly reload if the view survived.
                run, _ = start(fixture, page)
                hold_refresh = True
                sockets[-1].close(code=1011)
                expect(page.locator('.connection')).to_have_text('DISCONNECTED')
                expect(page.locator('[data-action=run]')).to_be_disabled()
                expect(page.locator('[data-action=cancel]')).to_be_disabled()
                deadline = time.monotonic() + 8
                while not held_replies and time.monotonic() < deadline:
                    if page.locator('.connection').inner_text() == 'LOCAL BEAM':
                        break  # Fresh authoritative remount; no old refresh required.
                    page.wait_for_timeout(50)
                if held_replies:
                    expect(page.locator('.connection')).to_have_text('DISCONNECTED')
                    expect(page.locator('[data-action=run]')).to_be_disabled()
                    hold_refresh = False
                    for route, message in held_replies:
                        route.send(message)
                hold_refresh = False
                expect(page.locator('.connection')).to_have_text('LOCAL BEAM', timeout=15000)
                if page.locator('.manifest').count():
                    assert run in page.locator('.manifest').inner_text()
                    if page.locator('.manifest .tag').inner_text() == 'running':
                        action(page, 'cancel')
                        terminal(page, 'cancelled')
                else:
                    expect(page.locator('[data-action=run]')).to_be_enabled()
                # Explicitly remount while another worker is active; the old view
                # cannot retain the new session's busy slot. Its deadline/owner
                # monitor bounds cleanup, even if graceful terminate is skipped.
                if page.locator('.manifest .tag').count() and page.locator('.manifest .tag').inner_text() == 'running':
                    action(page, 'cancel')
                    terminal(page, 'cancelled')
                fixture.clean(timeout=12)
                start(fixture, page)
                page.reload()
                expect(page.locator('.connection')).to_have_text('LOCAL BEAM')
                expect(page.locator('.manifest')).to_have_count(0)
                fixture.clean(timeout=12)
                new_run(fixture, page)
                assert not errors, errors
                browser.close()
            print('Real active-run lifecycle, evidence export and capacity gates passed.')
        except BaseException:
            log.seek(0)
            print(log.read().decode(errors='replace')[-18000:])
            raise
        finally:
            fixture.close()


if __name__ == '__main__':
    main()
