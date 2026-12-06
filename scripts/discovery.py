#!/usr/bin/env python3
"""Trusted, bounded source snapshot and conservative lexical candidate index.

No source execution, macro expansion, or arbitrary browser filesystem access.
Ranges are exact full lines covering a recognized syntax token, not AST body spans.
The Elixir CLI extractor remains available for actual AST feature extraction.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
RULES = json.loads((ROOT / 'priv/catalog/rules.json').read_text())
LIMIT_FILES, LIMIT_BYTES, LIMIT_TOTAL = 256, 262144, 8 * 1024 * 1024
MODULE = r'[A-Z][\w]*(?:\.[A-Z][\w]*)*'
# Replace strings/comments without moving source locations; retain atom names.
MASK = re.compile(r'"""[\s\S]*?"""|\'\'\'[\s\S]*?\'\'\'|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|\#[^\n]*')


def sha(data):
    return hashlib.sha256(data).hexdigest()


def stable(*parts):
    return sha('\0'.join(parts).encode())[:24]


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(',', ':')).encode()


def arity(text, start):
    """Count explicit parenthesized arguments; return None for unsupported syntax."""
    stack, parts, segment, end = ['('], [], start+1, start + 1
    pairs = {')': '(', ']': '[', '}': '{'}
    for end in range(start + 1, min(len(text), start + 8192)):
        c = text[end]
        if c in '([{':
            stack.append(c)
        elif c in ')]}':
            if not stack or stack.pop() != pairs[c]:
                return None
            if not stack:
                parts.append(text[segment:end].strip())
                if parts == ['']: return 0, end
                # A trailing keyword list is one Elixir argument.
                keywords = [bool(re.match(r'^[a-z_]\w*:',p)) for p in parts]
                if any(keywords):
                    first=keywords.index(True)
                    if not all(keywords[first:]): return None
                    return first+1,end
                return len(parts),end
        elif c == ',' and len(stack) == 1:
            parts.append(text[segment:end].strip());segment=end+1
    return None


def scan(path, raw, project):
    source = raw.decode('utf-8')
    lines = source.splitlines()
    def mask(m):
        # A quoted literal occupies one argument even though its content is masked.
        return ('' if m[0].startswith('#') else '~') + ''.join('\n' if c == '\n' else ' ' for c in (m[0] if m[0].startswith('#') else m[0][1:]))
    text = MASK.sub(mask, source)
    modules = list(re.finditer(r'(?m)^\s*defmodule\s+('+MODULE+r')\s+do\b', text))
    file_id = stable(project, path)
    file = dict(id=file_id, path=path, sha256=sha(raw), lines=len(lines))
    if len(modules) != 1:
        return file, [], [], ['Expected one literal module; skipped ambiguous file']
    module = modules[0][1]
    symbol = dict(id=stable(project,path,module), file_id=file_id, name=module, kind='module')
    facts, aliases, warnings, symbols = [], {}, [], [symbol]

    def add(feature, match, end=None):
        start = source.count('\n',0,match.start())+1
        stop = source.count('\n',0,match.end() if end is None else end)+1
        facts.append(dict(id=stable(symbol['id'],feature,str(start),str(stop)), symbol_id=symbol['id'],
                          file_id=file_id, feature=feature, start=start, end=stop,
                          excerpt='\n'.join(lines[start-1:stop]), sha256=file['sha256'], provenance='lexical'))

    add('module:'+module, modules[0]); symbol.update(start=facts[0]['start'], end=facts[0]['end'])
    # Only unique literal aliases at conventional module indentation. Grouped,
    # scoped, redefined and dynamic aliases are unresolved, never guessed.
    for m in re.finditer(r'(?m)^  alias\s+('+MODULE+r')(?:,\s*as:\s*([A-Z]\w*))?\s*$', text):
        key = m[2] or m[1].split('.')[-1]
        if key in aliases:
            aliases[key] = None
            warnings.append('Repeated alias '+key+' unresolved')
        else:
            aliases[key] = m[1]
        add('alias:'+key+'='+m[1],m)
    if re.search(r'(?m)^\s+alias\s+.*\{',text):
        warnings.append('Grouped aliases not resolved')
    def resolve(name):
        first,*rest=name.split('.')
        if first in aliases:
            return '.'.join([aliases[first]]+rest) if aliases[first] else None
        return name
    for m in re.finditer(r'(?m)^\s*use\s+('+MODULE+r')\b',text):
        if resolve(m[1]): add('use:'+resolve(m[1]),m)
    for m in re.finditer(r'(?m)^\s*@behaviour\s+(:[a-z_]+|'+MODULE+r')\b',text):
        name=resolve(m[1].lstrip(':'))
        if name: add('behaviour:'+name,m)
    for m in re.finditer(r'(?m)^\s*def\s+([a-z_]\w*[?!]?)\s*\(',text):
        a=arity(text,m.end()-1)
        if a:
            add(f'callback:{m[1]}/{a[0]}',m,a[1]+1)
            key=f'{module}.{m[1]}/{a[0]}'
            definition=dict(id=stable(project,path,key), file_id=file_id,name=key,kind='function',parent_id=symbol['id'],start=facts[-1]['start'],end=facts[-1]['end'])
            if not any(x['id']==definition['id'] for x in symbols): symbols.append(definition)
    for m in re.finditer(r'\b('+MODULE+r')\.([a-z_]\w*[?!]?)\s*\(',text):
        a=arity(text,m.end()-1); name=resolve(m[1])
        if a and name: add(f'call:{name}.{m[2]}/{a[0]}',m,a[1]+1)
    for m in re.finditer(r'\{\s*('+MODULE+r')\s*,',text):
        name=resolve(m[1])
        if name: add('tuple_reference:'+name,m)
    # Recognize only an explicit conventional literal children list followed
    # by a Supervisor.start_link(children, ...) call. This is still lexical
    # candidate evidence, not a proven dynamic supervision relation.
    children = re.search(r'(?m)^    children = \[', text)
    start = re.search(r'\bSupervisor\.start_link\(children,', text)
    if children and start and children.end() < start.start():
        body = text[children.end():start.start()]
        closing = re.search(r'(?m)^    \]', body)
        if closing:
            body = body[:closing.start()]
            for m in re.finditer(r'(?m)^      (?:\{\s*)?('+MODULE+r')(?=,|\s*$)', body):
                name = resolve(m[1])
                if name:
                    line = source.count('\n', 0, children.end() + m.start()) + 1
                    fact = dict(id=stable(symbol['id'],'child_spec_candidate:'+name,str(line),str(line)),
                                symbol_id=symbol['id'],file_id=file_id,feature='child_spec_candidate:'+name,
                                start=line,end=line,excerpt=lines[line-1],sha256=file['sha256'],provenance='lexical')
                    facts.append(fact)
    # A tuple reference is not a proven supervision relation.
    # Preserve all distinct lexical locations; no cross-module candidate joins.
    facts=list({f['id']:f for f in facts}.values())
    return file,symbols,facts,warnings


def build(root, project='tax', catalog_revision=None):
    root=root.resolve()
    files, symbols, facts, diagnostics = [], [], [], []
    total=0
    lib=root/'lib'
    if not lib.is_dir() or lib.is_symlink():
        raise ValueError('Expected trusted project lib/ directory')
    paths=sorted(lib.rglob('*.ex'))
    if len(paths)>LIMIT_FILES: raise ValueError('File budget exceeded')
    for p in paths:
        if p.is_symlink() or any(a.is_symlink() for a in p.parents if a!=root and root in a.parents):
            raise ValueError('Symlinks are not indexed')
        if not p.is_file() or p.stat().st_size>LIMIT_BYTES: raise ValueError('Invalid/oversized source')
        raw=p.read_bytes();total+=len(raw)
        if total>LIMIT_TOTAL: raise ValueError('Snapshot byte budget exceeded')
        rel=p.relative_to(root).as_posix()
        f,sy,fa,di=scan(rel,raw,project)
        files.append(f);symbols+=sy;facts+=fa
        diagnostics.extend(dict(file_id=f['id'],message=x) for x in di)
    revision='sha256:'+sha(canonical([project, RULES, [(f['path'],f['sha256']) for f in files]]))
    by_symbol={s['id']:[] for s in symbols}
    for f in facts: by_symbol[f['symbol_id']].append(f)
    candidates=[]
    for sy in symbols:
        if sy['kind']!='module': continue
        available=by_symbol[sy['id']]
        for rule in RULES['rules']:
            matched=[f['id'] for f in available if f['feature'] in rule['required']]
            missing=[key for key in rule['required'] if not any(f['feature']==key for f in available)]
            if matched:
                candidates.append(dict(id=stable(sy['id'],rule['id']),symbol_id=sy['id'],mechanism=rule['id'],
                    revision=revision,rule_version=RULES['version'],matched=matched,missing=missing,contradictions=[],
                    unresolved=['Semantic ownership, dynamic calls and exclusive mutation are not established'],
                    score=(len(rule['required'])-len(missing))/len(rule['required']),status='candidate'))
    return dict(schema_version='1.0.0',project=project,revision=revision,catalog_revision=catalog_revision,
                files=files,symbols=symbols,facts=facts,candidates=candidates,diagnostics=diagnostics)


def impact(old,new):
    before={f['path']:f['sha256'] for f in old['files']}; after={f['path']:f['sha256'] for f in new['files']}
    changed=sorted(p for p in before.keys()|after.keys() if before.get(p)!=after.get(p))
    # Cross-file relations may change: conservatively invalidate every review.
    stale=old['revision']!=new['revision'] or old.get('catalog_revision')!=new.get('catalog_revision')
    return dict(changed=changed,stale_candidate_ids=[c['id'] for c in old['candidates']] if stale else [],
                old_revision=old['revision'],new_revision=new['revision'])


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--root',type=Path,default=ROOT)
    p.add_argument('--project',default='tax');p.add_argument('--output',type=Path,required=True)
    p.add_argument('--previous',type=Path);args=p.parse_args()
    rev=json.loads((ROOT/'priv/catalog/machinery.json').read_text())['revision'] if args.root.resolve()==ROOT else None
    snap=build(args.root,args.project,rev)
    if args.previous:
        print(json.dumps(impact(json.loads(args.previous.read_text()),snap),indent=2))
    args.output.write_text(json.dumps(snap,indent=2,ensure_ascii=False)+'\n')
    print(f"{len(snap['files'])} files, {len(snap['symbols'])} symbols, {len(snap['facts'])} lexical facts, {len(snap['candidates'])} candidates")


if __name__=='__main__': main()
