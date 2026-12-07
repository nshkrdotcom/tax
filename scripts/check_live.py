#!/usr/bin/env python3
"""Smoke-test a running dev endpoint with Playwright and Chromium."""

import json

from playwright.sync_api import expect, sync_playwright
from browser_checks import browser_options, launch_chromium

ALL_IDS = ["admission", "core", "genserver", "delivery", "task", "supervisor", "registry", "pubsub", "journal", "liveview", "fence", "raft", "two-phase", "paxos"]


def click(page, action, identifier=None):
    selector = f'[data-action="{action}"]'
    if identifier is not None:
        selector += f'[data-id="{identifier}"]'
    page.locator(selector).first.click()


def select(page, identifier, base_url):
    if page.url != f"{base_url}/mechanisms/{identifier}":
        page.locator(f'.nav-item[data-id="{identifier}"]').click()
    expect(page).to_have_url(f"{base_url}/mechanisms/{identifier}")
    expect(page.locator(f'.nav-item.current[data-id="{identifier}"]')).to_be_visible()


def expect_observation(page, text):
    expect(page.locator(".timeline-row").filter(has_text=text).first).to_be_visible()


def main():
    options = browser_options(endpoint=True)
    base_url = options.base_url.rstrip("/")
    with sync_playwright() as playwright:
        browser = launch_chromium(playwright, options)
        primary = browser.new_page(viewport={"width": 1536, "height": 1024}, accept_downloads=True)
        mobile = browser.new_page(
            viewport={"width": 390, "height": 844}, reduced_motion="reduce"
        )
        sockets = []
        errors = []

        def track_socket(route):
            route.connect_to_server()
            sockets.append(route)

        primary.route_web_socket("**/live/websocket*", track_socket)
        for page in (primary, mobile):
            page.on("pageerror", lambda error: errors.append(str(error)))
            page.goto(f"{base_url}/mechanisms/admission")
            expect(page.locator(".connection")).to_have_text("LOCAL BEAM")
            for asset in ("app.js", "app.css", "tax.svg"):
                response = page.request.get(f"{base_url}/assets/{asset}")
                assert response.ok and response.body(), asset
            assert page.locator(".brand img").evaluate("img => img.complete && img.naturalWidth > 0")
            click(page, "mode", "observe")
            expect_observation(page, "Shared ledger heartbeat")

        first_event = primary.locator(".timeline-row .event-index").first.text_content()
        expect(mobile.locator(".timeline-row .event-index").first).to_have_text(first_event)
        assert mobile.evaluate("document.documentElement.scrollWidth <= innerWidth")

        run_button = primary.locator('[data-action="run"]')
        run_button.focus()
        run_button.press("Enter")
        expect(primary.locator(".step-note")).to_contain_text("Real GenServer commands completed")
        expect(primary.locator(".timeline-row").filter(has_text="Shared ledger heartbeat")).to_have_count(0)
        expect_observation(primary, "Permit acquired")
        timeline = primary.locator('.timeline-row').first
        timeline.focus()
        timeline.press("Space")
        expect(timeline).to_be_focused()
        expect(timeline).to_have_attribute("aria-current", "step")
        expect_observation(mobile, "Shared ledger heartbeat")

        completions = {
            "genserver": "Real GenServer commands completed",
            "delivery": "Actual gen_statem calls completed",
            "task": "Task result observed",
            "supervisor": "Restart observed",
            "registry": "Local lookup matched",
            "pubsub": "Local delivery observed",
        }
        for mechanism, completion in completions.items():
            select(primary, mechanism, base_url)
            click(primary, "run")
            expect(primary.locator(".provenance")).to_contain_text("OBSERVED")
            expect(primary.locator(".timeline-row").first).to_be_visible()
            expect(primary.locator(".step-note")).to_contain_text(completion)

        for mechanism, field in (("liveview", "mailbox_len"), ("journal", "evicted")):
            select(primary, mechanism, base_url)
            click(primary, "sample")
            expect(primary.locator(".state-content")).to_contain_text(field)

        # Every direct route and navigation entry must mount a real server session.
        for mechanism in ALL_IDS:
            primary.goto(f"{base_url}/mechanisms/{mechanism}")
            expect(primary.locator(".connection")).to_have_text("LOCAL BEAM")
            expect(primary.locator(f'.nav-item.current[data-id="{mechanism}"]')).to_be_visible()
            expect(primary.locator(".graph-node").first).to_be_visible()
            click(primary, "tab", "source")
            expect(primary.locator(".source-meta")).to_contain_text("SHA-256")
            assert "#L" in primary.locator(".source-link").get_attribute("href")
        primary.goto(f"{base_url}/mechanisms/admission")
        expect(primary.locator(".connection")).to_have_text("LOCAL BEAM")
        for mechanism in ALL_IDS[1:] + ["admission"]:
            select(primary, mechanism, base_url)
            expect(primary.locator(".graph-node").first).to_be_visible()
        for mechanism in ["core", "fence", "two-phase", "paxos", "raft", "admission"]:
            select(primary, mechanism, base_url)
            click(primary, "lens", "sequence")
            expect(primary.locator(".sequence-view")).to_be_visible()
            if mechanism in ["raft", "paxos"]:
                click(primary, "lens", "quorum")
                expect(primary.locator(".quorum-view tbody tr")).to_have_count(3)
                click(primary, "member", "B")
                expect(primary.locator(".member-inspector")).to_contain_text("Selected member B")
                click(primary, "next")
                click(primary, "next")
                expect(primary.locator(".quorum-context")).not_to_contain_text("Not sampled")
                expect(primary.locator(".state-content")).to_contain_text("ballot" if mechanism == "paxos" else "term")
                expect(primary.locator(".law-status").first).to_have_text("Holds at step")
        select(primary, "admission", base_url)
        click(primary, "mode", "model")
        scenario = primary.locator('[data-action="scenario"][data-id="identity"]')
        scenario.focus()
        scenario.press("Enter")
        expect(scenario).to_have_attribute("aria-pressed", "true")
        expect(scenario).to_be_focused()
        click(primary, "check")
        expect(primary.locator(".check-result")).to_contain_text("bounded_pass")
        primary.locator(".input-editor summary").click()
        primary.locator("#tax-capacity").fill("1")
        primary.locator("#tax-schedule").fill("acquire A\nacquire B\nrelease A")
        click(primary, "configure")
        expect(primary.locator(".counter")).to_have_text("1 / 4")
        click(primary, "run")
        expect(primary.locator(".manifest .tag")).to_have_text("completed")
        expect(primary.locator(".manifest tbody tr")).to_have_count(4)
        expect(primary.locator(".manifest tbody tr").filter(has_text="match")).to_have_count(4)
        # Accepted inputs survive invalid drafts; then exercise both finite endpoints.
        for capacity, schedule in [("0", "acquire A"), ("5", "acquire A"), ("1", ""), ("1", "acquire E"), ("1", "acquire A\n" * 17)]:
            primary.locator("#tax-capacity").fill(capacity)
            primary.locator("#tax-schedule").fill(schedule)
            click(primary, "configure")
            expect(primary.locator(".input-editor .evidence-warning")).to_contain_text("previously accepted input is unchanged")
            expect(primary.locator(".manifest .tag")).to_have_text("completed")
        for capacity, count in [(1, 1), (4, 16)]:
            primary.locator("#tax-capacity").fill(str(capacity))
            primary.locator("#tax-schedule").fill("\n".join(["acquire D"] * count))
            click(primary, "configure")
            expect(primary.locator(".counter")).to_have_text(f"1 / {count + 1}")
            click(primary, "run")
            expect(primary.locator(".manifest .tag")).to_have_text("completed")
            # Export while the model is selected: run evidence is separate.
            click(primary, "mode", "model")
            with primary.expect_download() as download:
                click(primary, "export")
            bundle = json.loads(download.value.path().read_text())
            manifest = bundle['manifest']
            assert manifest['inputs'] == {'capacity': capacity, 'actions': [{'op': 'acquire', 'key': 'D'}] * count}
            assert manifest['actions'] == manifest['inputs']['actions']
            assert len(bundle['observation']['events']) == count + 1
            assert not manifest['observation_gap']
        click(primary, "tab", "discovery")
        expect(primary.locator(".inspector-content")).to_contain_text("evidence, not proof")
        primary.locator(".candidate-list button").first.click()
        primary.locator("#tax-review-note").fill("Local acceptance review")
        click(primary, "review", "refined")
        expect(primary.locator(".inspector-content")).to_contain_text("Candidate · refined")
        click(primary, "review", "rejected")
        expect(primary.locator(".inspector-content")).to_contain_text("Candidate · rejected")
        click(primary, "review", "accepted")
        expect(primary.locator(".inspector-content")).to_contain_text("Candidate · accepted")
        mobile.add_style_tag(content="html {font-size:200% !important}")
        assert mobile.evaluate("document.documentElement.scrollWidth <= innerWidth+1")
        click(mobile, "mode", "model")
        expect(mobile.locator('[data-action="play"]')).to_be_disabled()
        for mechanism in ALL_IDS:
            select(mobile, mechanism, base_url)
            assert mobile.evaluate("document.documentElement.scrollWidth <= innerWidth+1"), mechanism
            graph = mobile.locator(".graph-node").last
            graph.focus()
            graph.press("Enter")
            expect(graph).to_be_focused()
            expect(graph).to_have_attribute("aria-pressed", "true")
            click(mobile, "lens", "sequence")
            assert mobile.evaluate("document.documentElement.scrollWidth <= innerWidth+1"), mechanism
        select(mobile, "admission", base_url)
        click(mobile, "mode", "observe")
        expect_observation(mobile, "Shared ledger heartbeat")
        click(mobile, "tab", "source")
        link = mobile.locator(".source-link")
        link.focus()
        old_head = mobile.locator(".step-note").inner_text()
        expect(mobile.locator(".step-note")).not_to_have_text(old_head, timeout=7000)
        expect(link).to_be_focused()
        # Chromium's computed accessibility tree (not a screen-reader audit).
        ax = mobile.context.new_cdp_session(mobile).send("Accessibility.getFullAXTree")
        roles = [(node.get('role', {}).get('value'), node.get('name', {}).get('value')) for node in ax['nodes'] if not node.get('ignored')]
        assert ('navigation', 'Mechanisms') in roles
        assert ('button', 'Run real command') in roles or any(role == 'button' and 'Run real command' in (name or '') for role, name in roles)
        assert any(role == 'status' for role, _ in roles)

        nav = primary.locator('.nav-item[data-id="raft"]')
        nav.focus()
        nav.press("Enter")
        expect(primary).to_have_url(f"{base_url}/mechanisms/raft")
        expect(nav).to_be_focused()
        node = primary.locator(".graph-node").last
        node.focus()
        node.press("Enter")
        expect(primary.locator(".inspector-header")).to_contain_text(
            node.locator(".node-title").text_content()
        )
        expect(primary.locator(".play-head")).to_contain_text("Initial state")
        expect(node).to_be_focused()
        assert node.evaluate("node => getComputedStyle(node.querySelector('.node-frame')).strokeWidth === '3px'")
        primary.add_style_tag(content="html {font-size:200% !important}")
        assert primary.evaluate("document.documentElement.scrollWidth <= innerWidth+1")

        sockets[-1].close(code=1011)
        expect(primary.locator(".connection")).to_have_text("DISCONNECTED")
        expect(primary.locator('[data-action="play"]')).to_be_disabled()
        expect(primary.locator(".connection")).to_have_text("LOCAL BEAM", timeout=15_000)
        expect(primary.locator('[data-action="play"]')).to_be_enabled()
        expect(primary.locator(".play-head")).to_contain_text("Initial state")
        click(primary, "next")
        expect(primary.locator(".play-head")).not_to_contain_text("Initial state")

        assert not errors, errors
        browser.close()

    print("Live browser smoke passed: two sessions, seven adapters, samples and reconnect.")


if __name__ == "__main__":
    main()
