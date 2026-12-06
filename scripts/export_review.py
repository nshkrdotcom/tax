#!/usr/bin/env python3
"""Export tracked Tax source and documentation as three plain-text bundles."""

import os
from pathlib import Path
import stat
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = Path("/tmp/tax")
DIVIDER = "=" * 72
GENERATED = {
    "MANIFEST.json",
    "preview/index.html",
    "preview/frames.json",
    "priv/catalog/discovery.json",
    "priv/catalog/machinery.json",
    "priv/static/assets/tax.svg",
    "experiments/formal/report.json",
    "experiments/formal/spec.ex",
    "experiments/foundry/projection.json",
}


def bundle(path):
    if path in GENERATED or path.startswith(("deps/", "_build/", "doc/", "priv/static/assets/app.")):
        return None
    if Path(path).suffix in {".ex", ".exs", ".heex"} or path == "mix.lock":
        return "elixir.txt"
    if Path(path).suffix == ".md" or path == "LICENSE":
        return "docs.txt"
    return "support.txt"


def main():
    OUTPUT.mkdir(mode=0o700, exist_ok=True)
    directory = OUTPUT.lstat()
    if not stat.S_ISDIR(directory.st_mode) or directory.st_uid != os.getuid():
        raise SystemExit(f"Expected a directory owned by the current user at {OUTPUT}")
    if directory.st_mode & 0o022:
        raise SystemExit(f"Refusing a group- or world-writable output directory: {OUTPUT}")

    files = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).split(b"\0")
    sections = {name: [] for name in ("elixir.txt", "support.txt", "docs.txt")}
    for path in sorted({os.fsdecode(file) for file in files if file}):
        name = bundle(path)
        source = ROOT / path
        if name is None or not source.is_file() or source.is_symlink():
            continue
        try:
            content = source.read_bytes().decode("utf-8")
        except UnicodeDecodeError:
            continue
        newline = "" if content.endswith("\n") else "\n"
        sections[name].append(f"{path}\n{DIVIDER}\n{content}{newline}{DIVIDER}\n")

    with tempfile.TemporaryDirectory(dir=OUTPUT) as staging:
        for name, entries in sections.items():
            staged = Path(staging) / name
            staged.write_text("\n".join(entries), encoding="utf-8")
            staged.replace(OUTPUT / name)
            print(f"{OUTPUT / name} ({len(entries)} files)")


if __name__ == "__main__":
    main()
