#!/usr/bin/env python3
"""Write or verify the local source inventory; never include runtime evidence."""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / 'MANIFEST.json'
EXCLUDED_DIRS = {'.git', 'deps', '_build', 'doc', 'cover', '.elixir_ls',
                 '__pycache__', 'node_modules', 'evidence-local', '.pytest_cache'}
EXCLUDED_FILES = {'MANIFEST.json', 'erl_crash.dump', 'priv/static/cache_manifest.json'}
REQUIRED = {'.formatter.exs', '.gitignore', 'mix.exs', 'mix.lock', 'README.md', 'HANDOFF.md',
            'assets/js/workbench.mjs', 'assets/css/app.css', 'priv/static/assets/tax.svg',
            'priv/catalog/machinery.json', 'priv/catalog/discovery.json', 'priv/catalog/schema.json',
            'preview/index.html', 'test/tax_web/workbench_lifecycle_test.exs',
            'scripts/check_live_lifecycle.py', 'scripts/live_fixture.exs'}


def inventory():
    result = []
    for file in sorted(ROOT.rglob('*')):
        rel = file.relative_to(ROOT)
        name = rel.as_posix()
        if any(part in EXCLUDED_DIRS for part in rel.parts) or name in EXCLUDED_FILES:
            continue
        if not file.is_file() or file.suffix in {'.pyc', '.plt', '.hash', '.ez'}:
            continue
        if name.startswith('priv/static/assets/app.'):
            continue
        if file.is_symlink():
            raise ValueError(f'Symlink not permitted in source inventory: {name}')
        data = file.read_bytes()
        result.append({'path': name, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()})
    assert REQUIRED <= {entry['path'] for entry in result}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    files = inventory()
    revision = json.loads((ROOT / 'priv/catalog/machinery.json').read_text())['revision']
    if args.write:
        metadata = {'project': 'tax', 'version': '0.1.0',
                    'baseline_commit': '8a3cc32c8f3e33aff49eece19581fcc318c617bc',
                    'kind': 'local application closeout source inventory; not runtime evidence',
                    'revision': revision, 'files': files}
        MANIFEST.write_text(json.dumps(metadata, indent=2) + '\n')
    else:
        manifest = json.loads(MANIFEST.read_text())
        assert manifest['revision'] == revision, 'catalog revision differs'
        expected = {entry['path']: entry for entry in manifest['files']}
        current = {entry['path']: entry for entry in files}
        assert expected.keys() == current.keys(), (expected.keys() - current.keys(), current.keys() - expected.keys())
        changed = [name for name in expected if expected[name] != current[name]]
        assert not changed, f'Source digests differ: {changed}'
    print(f'Source inventory {"written" if args.write else "verified"}: {len(files)} files, {revision}')


if __name__ == '__main__':
    main()
