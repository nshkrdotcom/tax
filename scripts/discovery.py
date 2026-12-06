#!/usr/bin/env python3
"""Bounded trusted-local discovery; BEAM AST extraction, never source evaluation.

Python owns filesystem boundaries, exact source slices, stable IDs and revision
serialization. Elixir owns parsing, lexical resolution and rule ranking.
The explicit --legacy flag is only the no-BEAM transition/diagnostic path.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
from collections import Counter

from legacy_discovery import build as legacy_build

ROOT = Path(__file__).resolve().parents[1]
RULE_PATH = ROOT / 'priv/catalog/rules.json'
RULES = json.loads(RULE_PATH.read_text())
LIMIT_FILES, LIMIT_BYTES, LIMIT_TOTAL = 256, 262144, 8 * 1024 * 1024


def sha(data):
    return hashlib.sha256(data).hexdigest()


def canonical(obj):
    return json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(',', ':')).encode()


def stable(*parts):
    return sha('\0'.join(parts).encode())[:24]


def source_snapshot(root):
    root = root.resolve()
    lib = root / 'lib'
    if not lib.is_dir() or lib.is_symlink():
        raise ValueError('Expected a trusted project with a real lib/ directory')
    total = 0
    sources = []
    # Refuse symlinks, including directory symlinks that rglob would silently omit.
    for path in sorted(lib.rglob('*')):
        if path.is_symlink():
            raise ValueError(f'Symlinks are not indexed: {path.relative_to(root)}')
        if path.suffix != '.ex':
            continue
        if len(sources) >= LIMIT_FILES:
            raise ValueError('File budget exceeded')
        if not path.is_file() or path.stat().st_size > LIMIT_BYTES:
            raise ValueError('Invalid/oversized source')
        with path.open('rb') as source:
            raw = source.read(LIMIT_BYTES + 1)
        total += len(raw)
        if len(raw) > LIMIT_BYTES or total > LIMIT_TOTAL:
            raise ValueError('Snapshot byte budget exceeded')
        sources.append({'path': path.relative_to(root).as_posix(), 'source': raw.decode('utf-8')})
    return sources


def ast_extract(sources):
    with tempfile.TemporaryDirectory(prefix='tax-ast-') as tmp:
        request, result = Path(tmp) / 'source.json', Path(tmp) / 'ast.json'
        request.write_bytes(canonical(sources))
        subprocess.run(['mix', 'tax.extract', str(request), str(result)], cwd=ROOT, check=True)
        extracted = json.loads(result.read_text())
    if [x['path'] for x in extracted] != [x['path'] for x in sources]:
        raise ValueError('Extractor did not return the exact snapshot order')
    return extracted


def revision_for(project, parser, files):
    paths = ['scripts/discovery.py', 'priv/catalog/rules.json']
    if parser == 'ast-v1':
        paths += ['lib/tax/knowledge/extractor.ex', 'lib/tax/knowledge/matcher.ex', 'lib/mix/tasks/tax.extract.ex']
    else:
        paths += ['scripts/legacy_discovery.py']
    tooling = [(path, sha((ROOT / path).read_bytes())) for path in paths]
    return 'sha256:' + sha(canonical([project, parser, tooling, [(f['path'], f['sha256']) for f in files]]))


def build(root, project='tax', catalog_revision=None, *, legacy=False):
    if legacy:
        # Validate the same input boundary before invoking the historical parser.
        source_snapshot(root)
        snapshot = legacy_build(root, project, catalog_revision)
        snapshot['parser'] = 'lexical-v1'
        snapshot['revision'] = revision_for(project, snapshot['parser'], snapshot['files'])
        for candidate in snapshot['candidates']:
            candidate['revision'] = snapshot['revision']
        return snapshot

    sources = source_snapshot(root)
    extracted = ast_extract(sources)
    files, symbols, facts, candidates, diagnostics = [], [], [], [], []
    for source, parsed in zip(sources, extracted):
        path, text = source['path'], source['source']
        lines = text.splitlines()
        file_id = stable(project, path)
        file = dict(id=file_id, path=path, sha256=sha(text.encode()), lines=len(lines))
        files.append(file)
        diagnostics.extend(dict(d, file_id=file_id) for d in parsed['diagnostics'])
        names = Counter(m['name'] for m in parsed['modules'])
        for module in parsed['modules']:
            name = module['name']
            identity = name if names[name] == 1 else f"{name}@{module['start']}"
            if names[name] > 1:
                diagnostics.append(dict(file_id=file_id, message=f'Repeated module {name}; occurrences kept separate'))
            symbol_id = stable(project, path, identity)
            symbol = dict(id=symbol_id, file_id=file_id, name=name, kind='module',
                          start=module['start'], end=module['end'])
            symbols.append(symbol)
            for function in module['functions']:
                symbols.append(dict(id=stable(project, path, function['name']) if names[name] == 1 else stable(symbol_id, function['name']), file_id=file_id,
                                    name=function['name'], kind='function', parent_id=symbol_id,
                                    start=function['start'], end=function['end']))
            module_facts = []
            for fact in module['facts']:
                first, last = fact['start'], fact['end']
                if not 1 <= first <= last <= len(lines):
                    raise ValueError(f'Invalid parser range {path}:{first}-{last}')
                feature = fact['feature']
                module_facts.append(dict(id=stable(symbol_id, feature, str(first), str(last)),
                                         symbol_id=symbol_id, file_id=file_id, feature=feature,
                                         start=first, end=last, excerpt='\n'.join(lines[first-1:last]),
                                         sha256=file['sha256'], provenance='ast'))
            facts.extend(module_facts)
            for ranked in module['candidates']:
                matched = [f['id'] for f in module_facts if f['feature'] in ranked['matched']]
                candidates.append(dict(id=stable(symbol_id, ranked['id']), symbol_id=symbol_id,
                                       mechanism=ranked['id'], rule_version=RULES['version'],
                                       matched=matched, missing=ranked['missing'], contradictions=[],
                                       unresolved=['Macro expansion, dynamic dispatch, effective ownership and supervision are not established'],
                                       score=ranked['score'], status='candidate'))
    revision = revision_for(project, 'ast-v1', files)
    for candidate in candidates:
        candidate['revision'] = revision
    return dict(schema_version='1.0.0', project=project, parser='ast-v1', revision=revision,
                catalog_revision=catalog_revision, files=files, symbols=symbols, facts=facts,
                candidates=candidates, diagnostics=diagnostics)


def impact(old, new):
    before = {f['path']: f['sha256'] for f in old['files']}
    after = {f['path']: f['sha256'] for f in new['files']}
    changed = sorted(p for p in before.keys() | after.keys() if before.get(p) != after.get(p))
    stale = old['revision'] != new['revision'] or old.get('catalog_revision') != new.get('catalog_revision')
    return dict(changed=changed, stale_candidate_ids=[c['id'] for c in old['candidates']] if stale else [],
                old_revision=old['revision'], new_revision=new['revision'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--project', default='tax')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--previous', type=Path)
    parser.add_argument('--legacy', action='store_true', help='Explicit historical lexical parser (no BEAM)')
    args = parser.parse_args()
    rev = json.loads((ROOT / 'priv/catalog/machinery.json').read_text())['revision'] if args.root.resolve() == ROOT else None
    snap = build(args.root, args.project, rev, legacy=args.legacy)
    if args.previous:
        print(json.dumps(impact(json.loads(args.previous.read_text()), snap), indent=2))
    args.output.write_text(json.dumps(snap, indent=2, ensure_ascii=False, sort_keys=True) + '\n')
    print(f"{len(snap['files'])} files, {len(snap['symbols'])} symbols, {len(snap['facts'])} {snap['parser']} facts, {len(snap['candidates'])} candidates")


if __name__ == '__main__':
    main()
