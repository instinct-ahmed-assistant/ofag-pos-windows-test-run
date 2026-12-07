#!/usr/bin/env python3
"""Identity guard: stop a tree whose history carries a value we must never publish.

What it proves: every blob reachable from every ref in this clone was read, in UTF-8 and
UTF-16LE, split into digit runs and word tokens, and none matched the blocklist; and no
commit carries a path under candidates/ or a src/ tree.
What it does not prove: it cannot see a value that is not in the blocklist, it cannot see
objects that are no longer reachable, and it says nothing outside this clone.

The blocklist holds sha256 hashes only, so this file reveals no value.
Exit codes: 0 clean, 1 a hit, 2 nothing was scanned (which is not a pass).
"""
import hashlib, json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
plain = [a for a in sys.argv[1:] if not a.startswith('-')]
REPO = plain[0] if plain else os.path.join(HERE, '..', '..')
EXTRA = [a.split('=', 1)[1] for a in sys.argv[1:] if a.startswith('--also=')]
BLOCK = json.load(open(os.path.join(HERE, 'blocklist.json'), encoding='utf-8'))['entries']
KIND = {e['sha256']: e['kind'] for e in BLOCK}
BAD_PATH = re.compile(r'(^|/)(candidates|src)/')

def norm(s):
    s = s.strip().lower()
    d = re.sub(r'\D', '', s)
    if s.startswith('+20'):
        s = '0' + s[3:]
    elif s.startswith('20') and len(d) >= 12:
        s = '0' + d[2:]
    return re.sub(r'[^\w\u0600-\u06FF]+', '', s)

TOKEN = re.compile(r'\d[\d\s\-+]{6,}\d|[^\W\d_]{2,}(?:[ \t]+[^\W\d_]{2,})?', re.UNICODE)

def hits(text):
    found = set()
    for m in TOKEN.finditer(text):
        h = hashlib.sha256(norm(m.group(0)).encode()).hexdigest()
        if h in KIND:
            found.add(KIND[h])
    return found

def git(*a, data=None):
    return subprocess.run(['git', '-C', REPO, *a], capture_output=True, check=True, input=data).stdout

commits = sorted(set(git('rev-list', '--all').decode().split() + (git('rev-list', *EXTRA).decode().split() if EXTRA else [])))
if not commits:
    print('IDENTITY GUARD: no commits in this clone, so nothing was scanned and this is not a pass')
    sys.exit(2)

path_of, blob_of, path_hits = {}, set(), []
for c in commits:
    for rec in git('ls-tree', '-r', '-z', '--full-tree', c).decode('utf-8', 'replace').split('\0'):
        if not rec.strip():
            continue
        meta, path = rec.split('\t', 1)
        parts = meta.split()
        if len(parts) < 3:
            continue
        path_of.setdefault(parts[2], path)
        if parts[1] == 'blob':
            blob_of.add(parts[2])
        if BAD_PATH.search(path):
            path_hits.append((c[:10], path))

order = sorted(blob_of)
stream = git('cat-file', '--batch', data=('\n'.join(order) + '\n').encode())
pos, value_hits = 0, []
for sha in order:
    nl = stream.index(b'\n', pos)
    header = stream[pos:nl].split()
    pos = nl + 1
    if len(header) < 3 or header[1] != b'blob':
        continue
    size = int(header[2])
    data = stream[pos:pos + size]
    pos += size + 1
    found = hits(data.decode('utf-8', 'replace')) or hits(data.decode('utf-16-le', 'replace'))
    if found:
        value_hits.append((sha, path_of.get(sha, '(path not in this ref set)'), sorted(found)))

print(f'IDENTITY GUARD: {len(commits)} commits, {len(order)} unique blobs read, blocklist {len(BLOCK)} entries')
print(f'IDENTITY GUARD: value hits {len(value_hits)}, forbidden-path hits {len(path_hits)}')
for sha, path, kinds in value_hits:
    print(f'IDENTITY GUARD HIT value: {path} ({sha[:10]}) kinds={",".join(kinds)}')
for c, path in path_hits[:20]:
    print(f'IDENTITY GUARD HIT path: {path} in {c} (app source and candidates/ are not allowed in this public repo)')
sys.exit(1 if (value_hits or path_hits) else 0)
