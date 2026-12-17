#!/usr/bin/env python3
"""BRACE GATE: a PowerShell file whose braces do not balance is not a program, and the workflow dies in
twenty seconds with "Missing closing '}'" instead of testing anything.

l511f (17 December): an edit replaced a one-line function together with its body, and the only thing that
noticed was a dispatched run's parse gate - one wasted run, and a red that says nothing about the app. This
runs before the push, on every .ps1 in native-run/, and refuses when braces, parentheses or brackets do not
balance outside comments and quoted strings.

It is a counter, not a parser: it cannot prove a file is valid PowerShell. It catches the one class that
costs a run and nothing else, and the run's own parse gate stays the authority.

Usage: ps-brace-gate.py ROOT
Exit:  0 balanced, 1 a file does not balance (file, line and running depth printed)
"""
import sys, os, glob

def depth_scan(path):
    src = open(path, encoding='utf-8-sig', errors='replace').read()
    pairs = {'{': '}', '(': ')', '[': ']'}
    closers = {v: k for k, v in pairs.items()}
    stack = []
    i, line, n = 0, 1, len(src)
    while i < n:
        c = src[i]
        if c == '\n':
            line += 1; i += 1; continue
        if c == '`':                      # backtick escape outside strings (line continuation / escaped char)
            i += 2; continue
        if c == '<' and src.startswith('<#', i):   # block comment
            j = src.find('#>', i + 2)
            line += src.count('\n', i, j if j > 0 else n)
            i = (j + 2) if j > 0 else n
            continue
        if c == '#':                      # line comment
            j = src.find('\n', i)
            i = j if j > 0 else n
            continue
        if c in ('"', "'"):
            q = c; i += 1
            while i < n:
                if src[i] == '`' and q == '"':
                    i += 2; continue
                if src[i] == q:
                    if q == "'" and i + 1 < n and src[i + 1] == "'":
                        i += 2; continue
                    i += 1; break
                if src[i] == '\n':
                    line += 1
                i += 1
            continue
        if c in pairs:
            stack.append((c, line))
        elif c in closers:
            if not stack or stack[-1][0] != closers[c]:
                return [(line, 'unexpected %s' % c)]
            stack.pop()
        i += 1
    return [(ln, 'unclosed %s' % ch) for ch, ln in stack]

root = sys.argv[1] if len(sys.argv) > 1 else '.'
files = sorted(glob.glob(os.path.join(root, 'native-run', '*.ps1')))
if not files:
    print('BRACE GATE: no .ps1 files found under %s/native-run - refusing to report a pass on an empty scan' % root)
    sys.exit(1)
bad = 0
for f in files:
    problems = depth_scan(f)
    if problems:
        bad += 1
        print('FAIL %s: %d unbalanced, first at line %d (%s)' % (os.path.basename(f), len(problems), problems[0][0], problems[0][1]))
        for ln, why in problems[:5]:
            print('       line %d: %s' % (ln, why))
print('BRACE GATE %s: %d file(s), %d unbalanced' % ('PASSED' if bad == 0 else 'FAILED', len(files), bad))
sys.exit(1 if bad else 0)
