#!/usr/bin/env python3
"""Write or verify the local source inventory; never include runtime evidence."""
import argparse
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / 'MANIFEST.json'
EXCLUDED_DIRS = {'.git', 'deps', '_build', 'doc', 'cover', '.elixir_ls',
                 '__pycache__', 'node_modules', 'evidence-local', '.pytest_cache', '.venv', 'venv'}
EXCLUDED_FILES = {'MANIFEST.json', 'erl_crash.dump', 'priv/static/cache_manifest.json'}
REQUIRED = {'.formatter.exs', '.gitignore', 'mix.exs', 'mix.lock', 'README.md', 'HANDOFF.md',
            'assets/js/workbench.mjs', 'assets/css/app.css', 'priv/static/assets/tax.svg',
            'priv/catalog/machinery.json', 'priv/catalog/discovery.json', 'priv/catalog/schema.json',
            'preview/index.html', 'test/tax_web/workbench_lifecycle_test.exs',
            'scripts/check_live_lifecycle.py', 'scripts/live_fixture.exs', 'scripts/regenerate.py',
            'scripts/check_preview_parity.py', 'scripts/check_renderer.py', 'scripts/check_live_interactions.py',
            'lib/tax/core/preview.ex', 'lib/mix/tasks/tax.extract.ex', 'lib/mix/tasks/tax.preview.ex',
            'test/tax/next_correctness_test.exs', 'test/tax/extractor_test.exs', 'test/tax/preview_test.exs'}


def inventory():
    result = []
    for file in sorted(ROOT.rglob('*')):
        rel = file.relative_to(ROOT)
        name = rel.as_posix()
        if any(part in EXCLUDED_DIRS for part in rel.parts) or name in EXCLUDED_FILES or file.name == '.env' or file.name.startswith('.env.'):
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


def derived_status(revision):
    discovery = json.loads((ROOT / 'priv/catalog/discovery.json').read_text())
    assert discovery['catalog_revision'] == revision, 'discovery/catalog revision differs'
    html = (ROOT / 'preview/index.html').read_text()
    match = re.search(r'revision:"(sha256:[0-9a-f]{64})",discovery,preview:true', html)
    assert match, 'Cannot identify embedded preview catalog revision'
    preview_revision = match.group(1)
    frame_path = ROOT / 'preview/frames.json'
    if frame_path.exists():
        frame_revision = json.loads(frame_path.read_text())['catalog_revision']
        assert frame_revision == preview_revision == revision, 'stale reducer preview'
        assert discovery['parser'] == 'ast-v1', 'full generation requires AST index'
        preview_status = 'reducer-exported illustrative fixture'
    else:
        frame_revision = None
        preview_status = 'historical illustrative fixture; regenerate with BEAM'
    catalog = json.loads((ROOT / 'priv/catalog/machinery.json').read_text())
    implementation = [(str(p.relative_to(ROOT)), hashlib.sha256(p.read_bytes()).hexdigest()) for p in sorted([*(ROOT / 'lib').rglob('*.ex'), ROOT / 'priv/catalog/rules.json', ROOT / 'mix.lock'])]
    current = 'sha256:' + hashlib.sha256(json.dumps([implementation, catalog['mechanisms']], sort_keys=True).encode()).hexdigest()
    atlas = json.loads((ROOT / 'priv/catalog/atlas.json').read_text()) if (ROOT / 'priv/catalog/atlas.json').exists() else {}
    return {'implementation_revision': current, 'legacy_matches_implementation': current == revision, 'atlas_revision': atlas.get('descriptor_revision'), 'discovery_revision': discovery['revision'], 'discovery_parser': discovery.get('parser', 'lexical-v1'),
            'preview_catalog_revision': preview_revision, 'preview_frames_revision': frame_revision,
            'preview_status': preview_status}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    files = inventory()
    revision = json.loads((ROOT / 'priv/catalog/machinery.json').read_text())['revision']
    derived = derived_status(revision)
    if args.write:
        metadata = {'project': 'tax', 'version': '0.1.0',
                    'baseline_commit': '739de443f2aa2ce7eab90eb90b7d886694a8e7bb',
                    'kind': 'local next-build source inventory; not runtime evidence',
                    'revision': revision, 'derived': derived, 'files': files}
        MANIFEST.write_text(json.dumps(metadata, indent=2) + '\n')
    else:
        manifest = json.loads(MANIFEST.read_text())
        assert manifest['revision'] == revision, 'catalog revision differs'
        assert manifest['derived'] == derived, 'derived artifact status differs'
        expected = {entry['path']: entry for entry in manifest['files']}
        current = {entry['path']: entry for entry in files}
        assert expected.keys() == current.keys(), (expected.keys() - current.keys(), current.keys() - expected.keys())
        changed = [name for name in expected if expected[name] != current[name]]
        assert not changed, f'Source digests differ: {changed}'
    print(f'Source inventory {"written" if args.write else "verified"}: {len(files)} files, {revision}')


if __name__ == '__main__':
    main()
