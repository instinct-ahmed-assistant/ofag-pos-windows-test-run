#!/usr/bin/env python3
"""Check every blob a push would make public against the identity blocklist.

A pre-commit hook is only a net where hooks are allowed to run; this reads the commits themselves, so it holds no matter what
core.hooksPath says. Like the rest of the guard it knows no value, only sha256 hashes and the kind of each entry.

Usage: scan-objects.py REV-RANGE      e.g. origin/main..HEAD
Exit codes: 0 clean, 1 a hit, 2 nothing could be read (which is not a pass).
"""
import hashlib, importlib.util, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('bc', os.path.join(HERE, 'blocklist-check.py'))
bc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bc)


def git(*args):
    return subprocess.run(['git', *args], capture_output=True)


def main(rng):
    listing = git('rev-list', '--objects', rng)
    if listing.returncode != 0:
        print(f'PUSH GUARD: could not read {rng}: {listing.stderr.decode().strip()}')
        return 2
    commits = git('rev-list', rng).stdout.decode().split()
    shas = sorted({line.split()[0] for line in listing.stdout.decode('utf-8', 'replace').splitlines() if line.strip()})
    blobs = tokens = 0
    hits = set()
    for sha in shas:
        if git('cat-file', '-t', sha).stdout.strip() != b'blob':
            continue
        data = git('cat-file', 'blob', sha).stdout
        blobs += 1
        for encoding in ('utf-8', 'utf-16-le'):
            for m in bc.TOKEN.finditer(data.decode(encoding, 'replace')):
                tokens += 1
                kind = bc.KIND.get(hashlib.sha256(bc.norm(m.group(0)).encode()).hexdigest())
                if kind:
                    hits.add(kind)
                    print(f'PUSH GUARD HIT: blob {sha[:10]} kind={kind}')
    print(f'PUSH GUARD: {rng} {len(commits)} commits, {blobs} blobs, {tokens} tokens compared against {len(bc.BLOCK)} hashed entries, hits {len(hits)}')
    return 1 if hits else 0


if __name__ == '__main__':
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
