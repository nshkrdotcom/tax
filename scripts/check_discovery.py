#!/usr/bin/env python3
"""Exact-range, reference, revision, invalidation and labeled fixture gates."""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

from discovery import ROOT, build, impact, sha, source_snapshot, LIMIT_BYTES, LIMIT_FILES


def validate(snapshot, root):
    files = {f['id']: f for f in snapshot['files']}
    symbols = {s['id']: s for s in snapshot['symbols']}
    facts = {f['id']: f for f in snapshot['facts']}
    assert len(files) == len(snapshot['files']) and len(symbols) == len(snapshot['symbols']) and len(facts) == len(snapshot['facts'])
    assert len({c['id'] for c in snapshot['candidates']}) == len(snapshot['candidates'])
    assert snapshot['parser'] in ('ast-v1', 'lexical-v1')
    for f in files.values():
        raw = (root / f['path']).read_bytes()
        assert sha(raw) == f['sha256']
        assert len(raw.decode().splitlines()) == f['lines']
    for sy in symbols.values():
        assert sy['file_id'] in files and 1 <= sy['start'] <= sy['end'] <= files[sy['file_id']]['lines']
        if 'parent_id' in sy:
            assert sy['parent_id'] in symbols and symbols[sy['parent_id']]['file_id'] == sy['file_id']
    for f in facts.values():
        file = files[f['file_id']]
        raw = (root / file['path']).read_bytes()
        lines = raw.decode().splitlines()
        assert file['sha256'] == f['sha256'] == sha(raw)
        assert f['excerpt'] == '\n'.join(lines[f['start'] - 1:f['end']])
        assert 1 <= f['start'] <= f['end'] <= len(lines) and f['symbol_id'] in symbols
        assert symbols[f['symbol_id']]['file_id'] == f['file_id']
        assert f['provenance'] == ('ast' if snapshot['parser'] == 'ast-v1' else 'lexical')
    for c in snapshot['candidates']:
        assert c['revision'] == snapshot['revision'] and c['symbol_id'] in symbols
        assert all(facts[f]['symbol_id'] == c['symbol_id'] for f in c['matched'])
        assert c['status'] == 'candidate' and 0 < c['score'] <= 1
    for d in snapshot['diagnostics']:
        assert d['file_id'] in files
        if 'start' in d:
            assert 1 <= d['start'] <= d['end'] <= files[d['file_id']]['lines']


def score(snapshot, labels):
    """Labels are a predeclared exhaustive positive set in the indexed scope.

    Optional excluded pairs are unadjudicated and not counted as negatives.
    Label before looking at the candidate output; partial labels inflate scores.
    """
    expected = {tuple(x) for x in labels['positives']}
    excluded = {tuple(x) for x in labels.get('excluded', [])}
    assert expected.isdisjoint(excluded)
    names = {s['id']: s['name'] for s in snapshot['symbols']}
    predicted = {(names[c['symbol_id']], c['mechanism']) for c in snapshot['candidates']} - excluded
    tp, fp, fn = predicted & expected, predicted - expected, expected - predicted
    return {'scope': labels['description'], 'parser': snapshot['parser'], 'revision': snapshot['revision'],
            'true_positive': sorted(tp), 'false_positive': sorted(fp), 'missed': sorted(fn),
            'precision': len(tp) / len(predicted) if predicted else None,
            'recall': len(tp) / len(expected) if expected else None,
            'candidates_to_review': len(predicted), 'excluded': sorted(excluded),
            'facts_to_review': sum(len(c['matched']) for c in snapshot['candidates']),
            'human_review_time': labels.get('human_review_time', 'not measured')}


def boundary_checks():
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        lib = root / 'lib'
        lib.mkdir()
        bad = lib / 'bad.ex'
        bad.write_bytes(b'x' * (LIMIT_BYTES + 1))
        try:
            source_snapshot(root)
        except ValueError:
            pass
        else:
            raise AssertionError('oversized source accepted')
        bad.unlink()
        bad.symlink_to(ROOT / 'lib/tax.ex')
        try:
            source_snapshot(root)
        except ValueError:
            pass
        else:
            raise AssertionError('symlink accepted')
        bad.unlink()
        for i in range(LIMIT_FILES + 1):
            (lib / f'{i}.ex').write_text('')
        try:
            source_snapshot(root)
        except ValueError:
            pass
        else:
            raise AssertionError('file budget exceeded but accepted')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--legacy', action='store_true', help='Verify explicit no-BEAM lexical transition')
    parser.add_argument('--root', type=Path, help='Independently labeled trusted project checkout')
    parser.add_argument('--snapshot', type=Path, help='Prebuilt index of the supplied checkout')
    parser.add_argument('--labels', type=Path, help='Independent exhaustive module/mechanism labels')
    args = parser.parse_args()
    if args.root or args.snapshot or args.labels:
        if not all((args.root, args.snapshot, args.labels)):
            parser.error('--root, --snapshot and --labels are required together')
        snapshot = json.loads(args.snapshot.read_text())
        validate(snapshot, args.root)
        assert snapshot == build(args.root, snapshot['project'], snapshot['catalog_revision'], legacy=args.legacy), 'stale snapshot'
        print(json.dumps(score(snapshot, json.loads(args.labels.read_text())), indent=2))
        return

    root = ROOT / 'experiments/held_out'
    snapshot = build(root, 'held-out-fixture', legacy=args.legacy)
    validate(snapshot, root)
    assert snapshot == build(root, 'held-out-fixture', legacy=args.legacy), 'non-deterministic index'
    report = score(snapshot, json.loads((root / 'labels.json').read_text()))
    assert len(report['true_positive']) == 4 and ('Benchmark.Decoy', 'genserver') in report['false_positive'] and ('Benchmark.Dynamic', 'task') in report['missed'], report
    with tempfile.TemporaryDirectory() as t:
        changed = Path(t) / 'fixture'
        shutil.copytree(root, changed)
        p = changed / 'lib/queue.ex'
        p.write_text(p.read_text() + '\n# edit\n')
        new = build(changed, 'held-out-fixture', legacy=args.legacy)
        result = impact(snapshot, new)
        assert result['changed'] == ['lib/queue.ex'] and len(result['stale_candidate_ids']) == len(snapshot['candidates'])
        assert {c['id'] for c in snapshot['candidates']} == {c['id'] for c in new['candidates']}
    boundary_checks()
    current = json.loads((ROOT / 'priv/catalog/discovery.json').read_text())
    rev = json.loads((ROOT / 'priv/catalog/machinery.json').read_text())['revision']
    assert current == build(ROOT, 'tax', rev, legacy=args.legacy), 'stale discovery index or incorrect parser mode'
    validate(current, ROOT)
    print(json.dumps(report, indent=2))
    print('Discovery checks passed: exact ranges, hashes, references, stable IDs, invalidation and input budgets')


if __name__ == '__main__':
    main()
