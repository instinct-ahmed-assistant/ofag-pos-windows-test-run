#!/usr/bin/env python3
"""pin-check: every value a candidate pin moves, checked in the file that carries it.

Written after the l504x pin (12 December) left two stale literals behind - $declared and POS_EXPECT_BUILD_SHA still held the
previous build's commit - so the run failed in the pre-flight on a good build. A pin was verified by the name of the candidate
rather than by every value it moves; this checks the values, both ways: each value the pin should carry must be present at
least once, and each value it replaced must be absent.

    python3 tools/pin-check.py --workflow .github/workflows/full-sweep.yml \
        --require l504x --require 2fa019a1... --require e96aa179... --require 91ab4600 \
        --forbid l504u --forbid 85003f17... --forbid 272f2273... --forbid 7f1dffff

Exit 0 only when every require is found and every forbid is absent.
"""
import argparse
import sys


def count(text, value):
    return text.count(value)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--workflow', required=True)
    ap.add_argument('--require', action='append', default=[])
    ap.add_argument('--forbid', action='append', default=[])
    args = ap.parse_args()

    with open(args.workflow, encoding='utf-8') as f:
        text = f.read()

    bad = 0
    for value in args.require:
        n = count(text, value)
        print('REQUIRE %-70s found %d %s' % (value, n, 'ok' if n > 0 else 'MISSING'))
        if n == 0:
            bad += 1
    for value in args.forbid:
        n = count(text, value)
        print('FORBID  %-70s found %d %s' % (value, n, 'ok' if n == 0 else 'STALE'))
        if n > 0:
            bad += 1
    print('RESULT pin-check fails=%d notexecuted=0' % bad)
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
