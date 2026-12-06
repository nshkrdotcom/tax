#!/usr/bin/env python3
"""Refresh local derived artifacts; no CI, external source evaluation or fake BEAM frames.

Full generation requires the locked Mix toolchain. --legacy-no-beam is an
explicit transition only: refresh catalog and lexical index, leave the
historical preview byte-for-byte intact, and record the boundary in inventory.
--check runs generation twice and compares to committed bytes, restoring files
on failure. Generation itself also runs twice to detect non-determinism.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
ARTIFACTS = ('priv/catalog/machinery.json', 'priv/catalog/discovery.json',
             'preview/frames.json', 'preview/index.html', 'priv/catalog/atlas.json', 'preview/atlas.html', 'MANIFEST.json')


def run(*args):
    print('+', *args, flush=True)
    subprocess.run(args, cwd=ROOT, check=True)


def python(script, *args):
    run(sys.executable, f'scripts/{script}', *args)


def snapshot():
    return {name: (ROOT / name).read_bytes() if (ROOT / name).is_file() else None for name in ARTIFACTS}


def restore(original):
    for name, data in original.items():
        path = ROOT / name
        if data is None:
            path.unlink(missing_ok=True)
        else:
            path.write_bytes(data)


def generate(legacy):
    python('build_catalog.py')
    args = ['--output', 'priv/catalog/discovery.json'] + (['--legacy'] if legacy else [])
    python('discovery.py', *args)
    if not legacy:
        with tempfile.TemporaryDirectory(prefix='tax-frames-') as temp:
            raw = Path(temp) / 'frames.json'
            run('mix', 'tax.preview', str(raw))
            # Canonical JSON makes the committed representation independent of
            # Jason's map iteration order, not independent of reducer semantics.
            frames = json.loads(raw.read_text())
            (ROOT / 'preview/frames.json').write_text(json.dumps(frames, indent=2, ensure_ascii=False, sort_keys=True) + '\n')
        python('build_preview.py')
        python('check_preview_parity.py')
    else:
        print('NO BEAM: historical preview preserved, no executable frame export generated.', flush=True)
    python('verify_catalog.py')
    python('build_atlas.py')
    python('build_atlas_preview.py')
    python('check_source.py', '--write')
    python('check_source.py')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--legacy-no-beam', action='store_true')
    parser.add_argument('--check', action='store_true', help='Also require the original committed artifacts to match')
    args = parser.parse_args()
    if not args.legacy_no_beam and not shutil.which('mix'):
        parser.error('Mix unavailable; full AST/model generation cannot run. Explicit --legacy-no-beam preserves the existing preview.')
    if args.legacy_no_beam:
        discovery = json.loads((ROOT / 'priv/catalog/discovery.json').read_text())
        if discovery.get('parser') == 'ast-v1' or (ROOT / 'preview/frames.json').exists():
            parser.error('Refusing to downgrade a completed AST/model generation to lexical mode')
    original = snapshot()
    try:
        generate(args.legacy_no_beam)
        first = snapshot()
        generate(args.legacy_no_beam)
        second = snapshot()
        drift = [name for name in ARTIFACTS if first[name] != second[name]]
        if drift:
            raise RuntimeError(f'Non-deterministic generation: {drift}')
        if args.legacy_no_beam and first['preview/index.html'] != original['preview/index.html']:
            raise RuntimeError('Historical preview was unexpectedly modified')
        if args.check:
            drift = [name for name in ARTIFACTS if original[name] != second[name]]
            if drift:
                raise RuntimeError(f'Committed artifacts are stale: {drift}; run regeneration without --check')
        for name, data in second.items():
            if data is not None:
                print(f'{hashlib.sha256(data).hexdigest()}  {name}')
        print('Two identical local generation passes verified' + (' (lexical transition; no new preview)' if args.legacy_no_beam else ' (AST and reducer export)'))
    except BaseException:
        restore(original)
        raise


if __name__ == '__main__':
    main()
