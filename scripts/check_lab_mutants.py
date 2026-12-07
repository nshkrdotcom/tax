#!/usr/bin/env python3
"""Isolated negative controls for actual lab enforcement; requires BEAM.

Never modify the supplied checkout. A mutant is killed only by a failing
ExUnit assertion, not by a compiler error or host failure.
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MUTANTS = [
    ('exact-epoch', 'lib/tax/lab/store_logic.ex', 'record.epoch == epoch and',
     'record.epoch <= epoch and', 'Store rejects a future epoch'),
    ('dedup', 'lib/tax/lab/store_logic.ex', 'r.effect != nil ->',
     'r.effect != nil and r.effect.payload != payload ->', 'Store rejects a future epoch'),
    ('reply-validation', 'lib/tax/lab/worker.ex',
     'channel == Process.whereis(Channel) and matching_reply?(kind, result, d.grant)',
     'channel == Process.whereis(Channel)', 'wrong reply result and old message identity'),
    ('capacity', 'lib/tax/lab/pool.ex', 'map_size(s.held) >= s.capacity ->',
     'map_size(s.held) > s.capacity ->', 'Pool rejects the next permit'),
    ('release-owner', 'lib/tax/lab/pool.ex', '%{pid: ^pid, ref: ref} ->',
     '%{pid: _owner_pid, ref: ref} ->', 'Pool rejects release by another incarnation'),
    ('storage-ack', 'lib/tax/lab/store.ex',
     'defp persist(%{file: file}, data), do: Storage.write(file, data)',
     'defp persist(%{file: file}, data) do\n    Storage.write(file, data)\n    :ok\n  end',
     'write, sync, close and rename failure'),
]


def main():
    if not shutil.which('mix'):
        raise SystemExit('BLOCKED: Mix unavailable')
    deps = ROOT / 'deps'
    if not deps.is_dir():
        raise SystemExit('BLOCKED: run mix deps.get with the locked dependencies first')
    test = ROOT / 'test/tax/lab_test.exs'
    for label, path, old, new, name in MUTANTS:
        line = next(i for i, text in enumerate(test.read_text().splitlines(), 1)
                    if f'test "{name}' in text)
        with tempfile.TemporaryDirectory(prefix='tax-mutant-') as tmp:
            checkout = Path(tmp) / 'tax'
            shutil.copytree(ROOT, checkout, ignore=shutil.ignore_patterns(
                '.git', 'deps', '_build', 'doc', '__pycache__', '.venv', 'evidence-local'))
            target = checkout / path
            src = target.read_text()
            if src.count(old) != 1:
                raise SystemExit(f'BLOCKED: mutation anchor changed: {label}')
            env = dict(os.environ, MIX_ENV='test', MIX_DEPS_PATH=str(deps),
                       MIX_BUILD_PATH=str(Path(tmp) / 'build'))
            env.pop('TAX_LAB', None)
            command = ['mix', 'test', f'test/tax/lab_test.exs:{line}', '--seed', '1001']
            baseline = subprocess.run(command, cwd=checkout, env=env, text=True,
                                      stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600)
            if baseline.returncode:
                print(baseline.stdout)
                raise SystemExit(f'BLOCKED: baseline failed for {label}')
            target.write_text(src.replace(old, new, 1))
            run = subprocess.run(command, cwd=checkout, env=env, text=True,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600)
            print(f'--- {label} ---\n{run.stdout}')
            if not run.returncode:
                raise SystemExit(f'SURVIVED: {label}')
            if not re.search(r'^Failed: 1 test$', run.stdout, re.MULTILINE) or not re.search(
                    r'Assertion with|match \(=\) failed', run.stdout):
                raise SystemExit(f'BLOCKED: not an assertion failure: {label}')
            print(f'KILLED: {label}')


if __name__ == '__main__':
    main()
