#!/usr/bin/env python3
"""Real Mix CLI and local archive acceptance, using only disposable paths."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def invoke(args, success=True):
    result = subprocess.run(args, cwd=ROOT, env={**os.environ, 'MIX_ENV': 'test'},
                            capture_output=True, text=True, timeout=90)
    if (result.returncode == 0) != success:
        raise AssertionError(f'{args}: {result.returncode}\n{result.stdout}\n{result.stderr}')
    return result.stdout + result.stderr


def main():
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        archive = root / 'archive'
        input_file = root / 'inputs.json'
        run_file = root / 'run.json'
        command = ['mix', 'tax.run', 'admission', '--inputs', str(input_file), '--output', str(run_file)]
        archive_command = [sys.executable, 'scripts/evidence_store.py', '--store', str(archive)]
        action = {'op': 'acquire', 'key': 'D'}
        for capacity, count in [(1, 1), (4, 16)]:
            inputs = {'capacity': capacity, 'actions': [action] * count}
            input_file.write_text(json.dumps(inputs))
            invoke(command)
            original = run_file.read_bytes()
            bundle = json.loads(original)
            m = bundle['manifest']
            assert m['inputs'] == inputs and m['actions'] == inputs['actions']
            assert m['status'] == 'completed' and not m['observation_gap']
            assert len(m['comparison']) == count + 1
            assert all(x['status'] == 'match' for x in m['comparison'])
            assert len(bundle['observation']['events']) == count + 1
            invoke(archive_command + ['import', str(run_file)])
            wrapped = json.loads(invoke(archive_command + ['get', '--', m['run_id']]))
            assert wrapped['bundle'] == bundle
            assert m['run_id'] in invoke(archive_command + ['list'])
            invoke(archive_command + ['import', str(run_file)], success=False)
            assert 'Cannot write new output file' in invoke(command, success=False)
            assert run_file.read_bytes() == original
            run_file.unlink()
        invalid = [{'capacity': 0, 'actions': [action]}, {'capacity': 5, 'actions': [action]},
                   {'capacity': '1', 'actions': [action]}, {'capacity': 1, 'actions': []},
                   {'capacity': 1, 'actions': [action] * 17},
                   {'capacity': 1, 'actions': [{'op': 'acquire', 'key': 'E'}]},
                   {'capacity': 1, 'actions': [{**action, 'extra': True}]}]
        for inputs in invalid:
            input_file.write_text(json.dumps(inputs))
            assert 'Invalid bounded inputs file' in invoke(command, success=False)
            assert not run_file.exists()
        input_file.write_text('{invalid')
        invoke(command, success=False)
        assert not run_file.exists()
        invoke(archive_command + ['import', str(input_file)], success=False)
        invoke(['mix', 'tax.run', 'raft'], success=False)
        invoke(['mix', 'tax.run', 'admission', 'unknown'], success=False)
        invoke(['mix', 'tax.check', 'admission', '7'], success=False)
    print('CLI boundary, normalized commands, exclusive output and archive reopen gates passed.')


if __name__ == '__main__':
    main()
