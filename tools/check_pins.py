#!/usr/bin/env python3
"""PIN-GUARD: the values that steer a download must match the real bytes.

l181: every workflow's -Zip / -ExpectZipSha / -ExpectExeSha must match the real zip and the exe inside it.
l493: narrowed. The guard checks the fields that steer a download and nothing else: -Zip, the inline $pinZip / $exePin,
      -ExpectZipSha, -ExpectExeSha, and -ExpectSeedSha / -ExpectSnapSha against the exe each one names. A 64-hex value
      anywhere else in a workflow is still a failure, except the exact values named by a [HISTORICAL-SHA-BLOCK: ...] marker,
      which is the record of an older candidate: that record is evidence, and a guard that deletes evidence to stay green is
      eating what it protects. The marker exempts the values it names, not the whole line, so a pin dropped on a record line is
      still checked.

Usage: check_pins.py ROOT [--fix]
Exit:  0 all pins match, 1 a pin disagrees or a stray 64-hex value sits outside the record.
"""
import sys, os, re, glob, zipfile, hashlib

root = sys.argv[1]
fix = "--fix" in sys.argv
RECORD = re.compile(r'\[HISTORICAL-SHA-BLOCK:([^\]]*)\]')
HEX = re.compile(r'(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])')
PIN = re.compile(r'-Expect(Zip|Exe|Seed|Snap)Sha\s+([0-9a-fA-F]{64})')
INLINE = re.compile(r"\$(pinZip|zipPin|pinExe|exePin)\s*=\s*'([0-9a-fA-F]{64})'")


def sha(b):
    return hashlib.sha256(b).hexdigest()


bad = 0
fields = 0
exempt = 0
stray_checked = 0
wfs = 0
for wf in sorted(glob.glob(os.path.join(root, ".github", "workflows", "*.yml"))):
    t = open(wf, encoding="utf-8").read()
    name = os.path.basename(wf)
    last = None
    # a record line exempts the exact values the marker names and nothing else, so a pin dropped on that line is still checked
    record_lines, record_values = set(), set()
    for i, l in enumerate(t.split("\n")):
        m = RECORD.search(l)
        if m:
            record_lines.add(i)
            record_values |= {h.lower() for h in HEX.findall(m.group(1))}
    exempt += len(record_values)
    for m in re.finditer(r'-Zip\s+\./(\S+\.zip)', t):
        zp = os.path.join(root, m.group(1))
        if not os.path.exists(zp):
            print("FAIL", name, "zip not found", m.group(1))
            bad += 1
            continue
        zb = open(zp, "rb").read()
        zs = sha(zb)
        z = zipfile.ZipFile(zp)
        ex = [x for x in z.namelist() if x.lower().endswith(".exe")]
        if not ex:
            print("FAIL", name, "no exe inside", m.group(1))
            bad += 1
            continue
        es = sha(z.read(ex[0]))
        last = (zs, es)
        if fix:
            t = re.sub(r'-ExpectZipSha\b.*?(?=\s-Expect(?:Seed|Snap)Sha\b|\s-SeedExe\b)',
                       "-ExpectZipSha " + zs + " -ExpectExeSha " + es, t, count=1, flags=re.S)
            t = re.sub(r"\$pinZip\s*=\s*'[0-9a-fA-F]{64}'", "$pinZip='" + zs + "'", t)
            t = re.sub(r"\$exePin\s*=\s*'[0-9a-fA-F]{64}'", "$exePin='" + es + "'", t)
            open(wf, "w", encoding="utf-8").write(t)
    if last:
        zs, es = last
        for kind, val in PIN.findall(t):
            fields += 1
            want = {"Zip": zs, "Exe": es}.get(kind)
            if want and val.lower() != want:
                print("FAIL", name, "-Expect" + kind + "Sha", val[:12], "!= real", want[:12])
                bad += 1
        for kind, val in INLINE.findall(t):
            fields += 1
            want = zs if kind.lower() in ("pinzip", "zippin") else es
            if val.lower() != want:
                print("FAIL", name, "$" + kind, val[:12], "!= real", want[:12])
                bad += 1
        allowed = {zs, es}
        for kind in ("Seed", "Snap"):
            sd = re.search(r'-' + kind + r'Exe\s+\./(\S+)', t)
            if sd and os.path.exists(os.path.join(root, sd.group(1))):
                allowed.add(sha(open(os.path.join(root, sd.group(1)), "rb").read()))
        for i, line in enumerate(t.split("\n")):
            for h in HEX.findall(line):
                if i in record_lines and h.lower() in record_values:
                    continue
                stray_checked += 1
                if h.lower() not in allowed:
                    print("FAIL", name, "64-hex value outside the record and outside the pins:", h)
                    bad += 1
        wfs += 1
print(f"PIN-GUARD checked {wfs} workflow zip pin(s), {fields} download field(s), "
      f"{stray_checked} other 64-hex value(s); {exempt} value(s) exempt inside the record:",
      "FAIL" if bad else "PASS")
sys.exit(1 if bad else 0)
