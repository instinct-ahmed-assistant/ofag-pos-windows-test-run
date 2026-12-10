#!/usr/bin/env python3
"""Check every file inside an archive against the identity guard's blocklist before it is published.

An artifact is a zip of whatever the run left behind: JSON, text, screenshots. This unpacks it and reads every file,
in UTF-8 and UTF-16LE, with the same blocklist and the same normalisation as tools/identity-guard/scan.py. Like the rest
of the guard it knows no value, only sha256 hashes and the kind of each entry.

Usage: scan-archive.py ARCHIVE [ARCHIVE ...]
Exit codes: 0 clean, 1 a hit, 2 nothing could be read (which is not a pass).
"""
import hashlib, importlib.util, os, sys, tempfile, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('bc', os.path.join(HERE, 'blocklist-check.py'))
bc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bc)


def check_bytes(data):
    tokens, hits = 0, set()
    for encoding in ('utf-8', 'utf-16-le'):
        for m in bc.TOKEN.finditer(data.decode(encoding, 'replace')):
            tokens += 1
            kind = bc.KIND.get(hashlib.sha256(bc.norm(m.group(0)).encode()).hexdigest())
            if kind:
                hits.add(kind)
    return tokens, hits


def main(archives):
    bad = 0
    for path in archives:
        if not os.path.exists(path) or os.path.getsize(path) == 0:
            print(f'ARCHIVE CHECK: {path} is missing or empty, so nothing was read and this is not a pass')
            return 2
        files = tokens = 0
        hits = set()
        with tempfile.TemporaryDirectory() as tmp:
            with zipfile.ZipFile(path) as z:
                for info in z.infolist():
                    if info.is_dir():
                        continue
                    files += 1
                    with z.open(info) as fh:
                        data = fh.read()
                    t, h = check_bytes(data)
                    tokens += t
                    if h:
                        print(f'ARCHIVE CHECK HIT: {os.path.basename(path)} -> {info.filename} kinds={",".join(sorted(h))}')
                        hits |= h
            print(f'ARCHIVE CHECK: {os.path.basename(path)} {os.path.getsize(path)} bytes, {files} files, {tokens} tokens compared against {len(bc.BLOCK)} hashed entries, hits {len(hits)}')
        bad += 1 if hits else 0
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
