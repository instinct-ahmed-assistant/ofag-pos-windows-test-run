#!/usr/bin/env python3
"""Identity guard, moved in front of the commit instead of behind the push.

scan.py reads every blob reachable from every ref, which is the right net after the fact and the wrong one before a
commit: it runs in CI, after the bytes are already on GitHub. This reads only what is staged, with the same
tools/identity-guard/blocklist.json, the same normalisation and the same token pattern, and refuses the commit that
would put a value in the tree. Nothing here knows a value either: the blocklist holds sha256 hashes and a kind.

Usage: staged-check.py [repo]      (a pre-commit hook passes the repo root)
Exit codes: 0 clean, 1 a hit, 2 nothing could be read (which is not a pass).
"""
import hashlib, importlib.util, json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('bc', os.path.join(HERE, 'blocklist-check.py'))
bc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bc)
BAD_PATH = re.compile(r'(^|/)(candidates|src)/')


def git(*args, data=None):
    return subprocess.run(['git', '-C', REPO, *args], capture_output=True, check=True, input=data).stdout


REPO = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..')
staged = [p for p in git('diff', '--cached', '--name-only', '-z', '--diff-filter=ACMR').decode('utf-8', 'replace').split('\0') if p]
if not staged:
    print('IDENTITY GUARD (staged): nothing staged, so nothing was read and this is not a pass')
    sys.exit(2)

tokens = 0
value_hits, path_hits = [], []
for path in staged:
    if BAD_PATH.search(path):
        path_hits.append(path)
    try:
        blob = git('cat-file', 'blob', f':{path}')
    except subprocess.CalledProcessError:
        print(f'IDENTITY GUARD (staged): could not read {path}, so it was not checked')
        sys.exit(2)
    for encoding in ('utf-8', 'utf-16-le'):
        for m in bc.TOKEN.finditer(blob.decode(encoding, 'replace')):
            tokens += 1
            kind = bc.KIND.get(hashlib.sha256(bc.norm(m.group(0)).encode()).hexdigest())
            if kind:
                value_hits.append((path, kind))

print(f'IDENTITY GUARD (staged): {len(staged)} staged files, {tokens} tokens compared against {len(bc.BLOCK)} hashed entries')
for path, kind in value_hits:
    print(f'IDENTITY GUARD (staged) HIT value: {path} kind={kind}')
for path in path_hits:
    print(f'IDENTITY GUARD (staged) HIT path: {path} (app source and candidates/ are not allowed in this public repo)')
if value_hits or path_hits:
    print('IDENTITY GUARD (staged): refused. This commit would put a blocked value or path into the repository.')
    sys.exit(1)
print('IDENTITY GUARD (staged): clean')
