#!/usr/bin/env python3
"""Check one text file against the identity guard's blocklist, without knowing any value.

The guard's blocklist holds sha256 hashes and a kind per entry, so this reads the same file and applies the same
normalisation and the same token pattern as scan.py does over git blobs. It exists so a run log can be checked
before it is published as a release asset, which is outside the clone the guard scans.

Usage: blocklist-check.py FILE
Exit codes: 0 clean, 1 a hit, 2 nothing was read.
"""
import hashlib, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
BLOCK = json.load(open(os.path.join(HERE, 'blocklist.json'), encoding='utf-8'))['entries']
KIND = {e['sha256']: e['kind'] for e in BLOCK}
TOKEN = re.compile(r'\d[\d\s\-+]{6,}\d|[^\W\d_]{2,}(?:[ \t]+[^\W\d_]{2,})?', re.UNICODE)


def norm(s):
    s = s.strip().lower()
    d = re.sub(r'\D', '', s)
    if s.startswith('+20'):
        s = '0' + s[3:]
    elif s.startswith('20') and len(d) >= 12:
        s = '0' + d[2:]
    return re.sub(r'[^\w\u0600-\u06FF]+', '', s)


def main(path):
    text = open(path, encoding='utf-8', errors='replace').read()
    if not text:
        print('BLOCKLIST CHECK: the file is empty, so nothing was read and this is not a pass')
        return 2
    seen, hits = 0, set()
    for m in TOKEN.finditer(text):
        seen += 1
        kind = KIND.get(hashlib.sha256(norm(m.group(0)).encode()).hexdigest())
        if kind:
            hits.add(kind)
    lines = text.count('\n') + 1
    print(f'BLOCKLIST CHECK: {lines} lines, {seen} tokens compared against {len(BLOCK)} hashed entries, hits {len(hits)}')
    for kind in sorted(hits):
        print(f'BLOCKLIST CHECK HIT: kind={kind}')
    return 1 if hits else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else '/dev/null'))
