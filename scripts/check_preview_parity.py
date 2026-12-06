#!/usr/bin/env python3
"""Verify generated preview embeds the exact reducer-exported illustrative frames."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    catalog = json.loads((ROOT / 'priv/catalog/machinery.json').read_text())
    artifact = json.loads((ROOT / 'preview/frames.json').read_text())
    assert artifact['catalog_revision'] == catalog['revision']
    html = (ROOT / 'preview/index.html').read_text()
    start = html.index('const modelFrames = ') + len('const modelFrames = ')
    embedded, _ = json.JSONDecoder().raw_decode(html[start:])
    assert embedded == artifact['frames']
    assert len(embedded) == len(catalog['mechanisms'])
    count = 0
    for card in catalog['mechanisms']:
        for scenario in card['scenarios']:
            frames = embedded[card['id']][scenario['id']]
            assert len(frames) == len(scenario['actions']) + 1
            assert [f['frame_id'] for f in frames] == [f'model:{i}' for i in range(len(frames))]
            assert all(f['provenance'] == 'illustrative' and f['laws'] == {} and f['causal_parents'] == [] for f in frames)
            if card['id'] == 'two-phase':
                assert all(f['state'] for f in frames)
                assert frames[0]['state'] == {'phase':'active','decision':'none','participant':'active'}
            count += 1
    assert count == sum(len(c['scenarios']) for c in catalog['mechanisms'])
    print(f'Preview parity: exact embedded reducer export, {count} scenarios, no law verdicts or causal observations')


if __name__ == '__main__':
    main()
