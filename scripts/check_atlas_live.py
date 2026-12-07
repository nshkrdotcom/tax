#!/usr/bin/env python3
"""Real two-client atlas gate against a running, opted-in loopback endpoint."""
import json
import re
from pathlib import Path
from playwright.sync_api import expect, sync_playwright
from browser_checks import LOOPBACK_URL, browser_options, launch_chromium

URL = LOOPBACK_URL + '/atlas/lab/lab.controller'


def controller(page):
    page.goto(URL)
    expect(page.locator('#atlas-command-form')).to_be_visible(timeout=15000)
    expect(page.locator('#atlas-command-name')).to_be_enabled(timeout=15000)
    return page


def command(page, name, **args):
    form = page.locator('#atlas-command-form')
    form.locator('#atlas-command-name').select_option(name)
    for key, value in args.items():
        field = form.locator(f'[name="{key}"]')
        if field.evaluate('(e) => e.tagName') == 'SELECT':
            field.select_option(str(value))
        else:
            field.fill(str(value))
    if form.locator('[name=confirmed]').count():
        form.locator('[name=confirmed]').check()
    form.locator('[type=submit]').click()
    expect(page.locator('#atlas-controls [role=status]')).to_contain_text('acknowledged', timeout=15000)


def reset(page, profile='volatile'):
    run = page.get_by_text('run id', exact=True).and_(page.locator('#atlas-state dt'))
    run = run.locator('xpath=following-sibling::dd[1]')
    previous = run.text_content(timeout=15000)
    command(page, 'reset_lab', profile=profile)
    # A reset acknowledgement can arrive before the shared sampler sees the new run.
    new_run = re.compile(rf"^(?!{re.escape(previous)}$)[\w-]+$")
    expect(run).to_have_text(new_run, timeout=15000)
    expect(page.get_by_text('Ready; commands are real', exact=True)).to_be_visible(timeout=15000)


def scenario(page, id):
    command(page, 'run_scenario', scenario_id=id)
    expect(page.locator('#atlas-scenario h3')).to_have_text(f'{id} · completed', timeout=30000)


def export(page):
    with page.expect_download(timeout=15000) as info:
        page.get_by_role('button', name='Export capture', exact=True).click()
    result = json.loads(Path(info.value.path()).read_text())
    capture = result['capture']
    assert capture['run_id'] and capture['epoch'] and result['vm_id']
    assert result['consistent_cut'] is False
    assert len(capture['records']) == capture['head'] <= 512
    assert capture['bytes'] <= 4 * 1024 * 1024
    seen = set()
    for i, e in enumerate(capture['records'], 1):
        assert e['capture_pos'] == i and e['run_id'] == capture['run_id']
        assert e['journal_epoch'] == capture['epoch']
        assert set(e['causal_parents']) <= seen
        assert e['event_id'] not in seen
        seen.add(e['event_id'])
    return capture


def exercise(browser):
    first_context = browser.new_context(accept_downloads=True)
    second_context = browser.new_context(accept_downloads=True)
    first, second = first_context.new_page(), second_context.new_page()
    errors = []
    for page in (first, second):
        page.on('pageerror', lambda e: errors.append(str(e)))
        controller(page)
    reset(first)
    expect(second.get_by_text('Ready; commands are real', exact=True)).to_be_visible(timeout=15000)
    scenario(first, 'S01')
    expect(second.get_by_role('button', name='effect_committed', exact=True)).to_be_visible(timeout=15000)
    old = export(second)
    assert sum(e['kind'] == 'effect_committed' for e in old['records']) == 1
    second.get_by_role('button', name='First', exact=True).click()
    expect(second.get_by_text('Replay · retained prefix', exact=True)).to_be_visible(timeout=15000)
    expect(second.get_by_role('button', name='effect_committed', exact=True)).to_have_count(0)
    expect(second.locator('#atlas-command-form [type=submit]')).to_be_disabled()
    position = second.locator('#atlas-position')
    second.get_by_role('button', name='Next', exact=True).click()
    expect(position).to_have_value('1')
    second.evaluate('history.back()')
    expect(position).to_have_value('0')
    second.evaluate('history.forward()')
    expect(position).to_have_value('1')
    second.get_by_role('button', name='First', exact=True).click()
    expect(position).to_have_value('0')
    second.get_by_role('button', name='Play replay').click()
    expect(second.locator('#atlas-position')).not_to_have_value('0', timeout=15000)
    second.get_by_role('button', name='Pause replay').click()
    second.get_by_role('button', name='First', exact=True).click()
    expect(second.locator('#atlas-position')).to_have_value('0', timeout=15000)
    reset(first)
    expect(second.locator('.atlas-context')).to_contain_text('Historical position unavailable', timeout=15000)
    expect(second.locator('#atlas-command-form [type=submit]')).to_be_disabled()
    second.get_by_role('button', name='Return live', exact=True).first.click()
    expect(second.get_by_text('Ready; commands are real', exact=True)).to_be_visible(timeout=15000)
    assert export(second)['run_id'] != old['run_id']
    scenario(first, 'S03')
    assert sum(e['kind'] == 'effect_committed' for e in export(second)['records']) == 1
    second.get_by_role('button', name='Declared view', exact=True).click()
    expect(second.locator('#atlas-command-form [type=submit]')).to_be_disabled(timeout=15000)
    assert not errors, errors
    first_context.close()
    second_context.close()


if __name__ == '__main__':
    options = browser_options()
    with sync_playwright() as p:
        browser = launch_chromium(p, options)
        try:
            exercise(browser)
        finally:
            browser.close()
    print('Atlas live two-client, replay invalidation, export and fixture gate passed.')
