#!/usr/bin/env python3
"""Opt-in local evidence archive. One immutable JSON bundle per run, no server or database."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
import time

MAX_BYTES=512*1024
MAX_RUNS=100
RUN=re.compile(r'[A-Za-z0-9_-]{1,64}\Z')
REV=re.compile(r'sha256:[a-f0-9]{64}\Z')


def validate(bundle):
    if not isinstance(bundle,dict): raise ValueError('Bundle must be an object')
    m=bundle['manifest']; o=bundle['observation']
    if not isinstance(m,dict) or not isinstance(o,dict): raise ValueError('Invalid manifest or observation')
    run=m['run_id']
    if not isinstance(run,str) or not isinstance(m['revision'],str) or not RUN.fullmatch(run) or not REV.fullmatch(m['revision']) or m['status'] not in {'completed','failed','cancelled'}:
        raise ValueError('Invalid finalized manifest')
    if not isinstance(m['started_at_ms'],int) or not isinstance(m['ended_at_ms'],int):
        raise ValueError('Missing lifecycle timestamps')
    events=o['events']
    if not isinstance(events,list) or len(events)>256: raise ValueError('Event budget exceeded')
    ids=set()
    for e in events:
        if not isinstance(e,dict): raise ValueError('Invalid observation record')
        if type(e['seq']) is not int or e['seq']<1: raise ValueError('Invalid journal sequence')
        if e['run_id']!=run or e['mechanism']!=m['mechanism'] or e['revision']!=m['revision']:
            raise ValueError('Foreign run, mechanism or revision')
        if e['journal_epoch']!=o['epoch'] or e['event_id']!=f"{e['journal_epoch']}:{e['seq']}" or e['event_id'] in ids:
            raise ValueError('Invalid journal identity')
        ids.add(e['event_id'])
    # New exports account for all accepted records within the selected scope.
    # Older exports remain readable; neither format certifies completeness.
    if m.get('observation_gap') is False:
        if m['status']!='completed' or o.get('unavailable') or (m.get('start_epoch') is not None and m['start_epoch']!=o['epoch']):
            raise ValueError('Manifest omits a known observation gap')
        capture=m.get('capture') or {}
        if capture.get('dropped',0)>0: raise ValueError('Manifest omits dropped observations')
        for event in capture.get('event_ids',[]):
            if event['mechanism']==m['mechanism'] and event['run_id']==run and event['event_id'] not in ids:
                raise ValueError('Manifest omits lost accepted observations')
        if any(e.get('missing_parents') for e in events): raise ValueError('Manifest omits missing causal evidence')
    return run


def read_json(path):
    if not path.is_file() or path.is_symlink() or path.stat().st_size>MAX_BYTES:
        raise ValueError('Invalid or oversized evidence file')
    return json.loads(path.read_bytes())


def store(root,bundle):
    run=validate(bundle);root.mkdir(mode=0o700,parents=True,exist_ok=True)
    if root.is_symlink(): raise ValueError('Archive directory cannot be a symlink')
    if len(list(root.glob('*.json')))>=MAX_RUNS: raise ValueError('Archive full; prune or delete explicitly')
    body=json.dumps(bundle,sort_keys=True,separators=(',',':')).encode()
    wrapper={'archive_schema':'1.0.0','sha256':hashlib.sha256(body).hexdigest(),'imported_at_ms':int(time.time()*1000),'bundle':bundle}
    raw=json.dumps(wrapper,indent=2).encode()+b'\n'
    if len(raw)>MAX_BYTES: raise ValueError('Archive byte budget exceeded')
    target=root/(run+'.json')
    # Same-directory temporary file and atomic no-overwrite link. Crash may leave
    # a hidden temporary file; it is never listed as an accepted run.
    fd,name=tempfile.mkstemp(dir=root,prefix='.pending-')
    try:
        with os.fdopen(fd,'wb') as f: f.write(raw);f.flush();os.fsync(f.fileno())
        os.link(name,target)
    finally:
        os.unlink(name)
    return target


def get(root,run):
    if not RUN.fullmatch(run): raise ValueError('Invalid run ID')
    wrapped=read_json(root/(run+'.json')); bundle=wrapped['bundle']
    raw=json.dumps(bundle,sort_keys=True,separators=(',',':')).encode()
    if hashlib.sha256(raw).hexdigest()!=wrapped['sha256'] or validate(bundle)!=run:
        raise ValueError('Archive integrity check failed')
    return wrapped


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--store',required=True,type=Path)
    sub=p.add_subparsers(dest='action',required=True)
    sub.add_parser('list');a=sub.add_parser('import');a.add_argument('path',type=Path)
    for action in ('get','delete'):
        a=sub.add_parser(action);a.add_argument('--run',dest='run_opt');a.add_argument('run',nargs='?')
    a=sub.add_parser('prune');a.add_argument('--older-than-days',type=int,required=True);a.add_argument('--apply',action='store_true')
    args=p.parse_args(); root=args.store
    if args.action in ('get','delete'):
        args.run=args.run_opt if args.run_opt is not None else args.run
        if args.run is None: p.error('the following arguments are required: run')
    try:
        if root.is_symlink(): raise ValueError('Archive directory cannot be a symlink')
        if args.action=='import': print(store(root,read_json(args.path)))
        elif args.action=='get': print(json.dumps(get(root,args.run),indent=2))
        elif args.action=='delete':
            get(root,args.run);(root/(args.run+'.json')).unlink();print('Deleted',args.run)
        elif args.action=='list':
            for path in sorted(root.glob('*.json')):
                w=get(root,path.stem);m=w['bundle']['manifest'];print(path.stem,m['revision'],m['status'])
        else:
            if args.older_than_days<1: raise ValueError('Minimum retention window is one day')
            cutoff=int(time.time()*1000)-args.older_than_days*86400000
            for path in sorted(root.glob('*.json')):
                w=get(root,path.stem)
                if w['imported_at_ms']<cutoff:
                    print('Delete' if args.apply else 'Would delete',path.stem)
                    if args.apply: path.unlink()
    except (OSError,ValueError,KeyError,TypeError) as exc: p.exit(1,f'Archive rejected: {exc}\n')

if __name__=='__main__': main()
