#!/usr/bin/env python3
"""Smoke-test a running dev endpoint with Playwright and Chromium."""

import os

from playwright.sync_api import expect, sync_playwright


BASE_URL = os.environ.get("TAX_BASE_URL", "http://127.0.0.1:4000").rstrip("/")


def click(page, action, identifier=None):
    selector = f'[data-action="{action}"]'
    if identifier is not None:
        selector += f'[data-id="{identifier}"]'
    page.locator(selector).first.click()


def select(page, identifier):
    page.locator(f'.nav-item[data-id="{identifier}"]').click()
    expect(page).to_have_url(f"{BASE_URL}/mechanisms/{identifier}")
    expect(page.locator(f'.nav-item.current[data-id="{identifier}"]')).to_be_visible()


def expect_observation(page, text):
    expect(page.locator(".timeline-row").filter(has_text=text).first).to_be_visible()


def main():
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=os.environ.get("TAX_CHROMIUM"))
        primary = browser.new_page()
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
            page.goto(f"{BASE_URL}/mechanisms/admission")
            expect(page.locator(".connection")).to_have_text("LOCAL BEAM")
            click(page, "mode", "observe")
            expect_observation(page, "Shared ledger heartbeat")

        first_event = primary.locator(".timeline-row .event-index").first.text_content()
        expect(mobile.locator(".timeline-row .event-index").first).to_have_text(first_event)
        assert mobile.evaluate("document.documentElement.scrollWidth <= innerWidth")

        click(primary, "run")
        expect(primary.locator(".step-note")).to_contain_text("Real GenServer commands completed")
        expect(primary.locator(".timeline-row").filter(has_text="Shared ledger heartbeat")).to_have_count(0)
        expect_observation(primary, "Permit acquired")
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
            select(primary, mechanism)
            click(primary, "run")
            expect(primary.locator(".provenance")).to_contain_text("OBSERVED")
            expect(primary.locator(".timeline-row").first).to_be_visible()
            expect(primary.locator(".step-note")).to_contain_text(completion)

        for mechanism, field in (("liveview", "mailbox_len"), ("journal", "evicted")):
            select(primary, mechanism)
            click(primary, "sample")
            expect(primary.locator(".state-content")).to_contain_text(field)

        for mechanism in ["core", "fence", "two-phase", "paxos", "raft", "admission"]:
            select(primary, mechanism)
            click(primary, "lens", "sequence")
            expect(primary.locator(".sequence-view")).to_be_visible()
            if mechanism in ["raft", "paxos"]:
                click(primary, "lens", "quorum")
                expect(primary.locator(".quorum-view tbody tr")).to_have_count(3)
                click(primary, "member", "B")
                expect(primary.locator(".member-inspector")).to_contain_text("Selected member B")
        select(primary, "admission")
        primary.locator(".input-editor summary").click()
        primary.locator("#tax-capacity").fill("1")
        primary.locator("#tax-schedule").fill("acquire A\nacquire B\nrelease A")
        click(primary, "configure")
        expect(primary.locator(".counter")).to_have_text("1 / 4")
        click(primary, "run")
        expect(primary.locator(".manifest .tag")).to_have_text("completed")
        expect(primary.locator(".manifest tbody tr")).to_have_count(4)
        expect(primary.locator(".manifest tbody tr").filter(has_text="match")).to_have_count(4)
        mobile.add_style_tag(content="html {font-size:200% !important}")
        assert mobile.evaluate("document.documentElement.scrollWidth <= innerWidth+1")
        click(mobile, "mode", "model")
        expect(mobile.locator('[data-action="play"]')).to_be_disabled()

        select(primary, "raft")
        node = primary.locator(".graph-node").last
        node.focus()
        node.press("Enter")
        expect(primary.locator(".inspector-header")).to_contain_text(
            node.locator(".node-title").text_content()
        )
        expect(primary.locator(".play-head")).to_contain_text("Initial state")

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
