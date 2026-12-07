"""Shared browser options for the local checks."""

import argparse
from pathlib import Path
from shutil import which

LOOPBACK_URL = "http://127.0.0.1:4000"


def browser_options(*, preview=False, endpoint=False):
    parser = argparse.ArgumentParser()
    parser.add_argument("--chromium", metavar="PATH", help="use an installed Chromium executable")
    if preview:
        parser.add_argument("--content", action="store_true", help="render HTML without direct file navigation")
    if endpoint:
        parser.add_argument("--base-url", default=LOOPBACK_URL, help="URL of the running local endpoint")
    return parser.parse_args()


def launch_chromium(playwright, options):
    executable = options.chromium
    if executable is None and not Path(playwright.chromium.executable_path).is_file():
        executable = which("chromium")
    return playwright.chromium.launch(executable_path=executable)
