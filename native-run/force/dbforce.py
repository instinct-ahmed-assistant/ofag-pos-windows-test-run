#!/usr/bin/env python3
"""Run one statement against the trial database, from outside the app.

Why this exists: the app holds its database open, so a file-level trick (an ACL,
a rename, a lock) cannot be relied on to break one call and leave the rest of the
app working. A second connection that changes the schema the code path needs does
break exactly that call, and the trial database is disposable, so nothing has to
be restored for a real shop.

Standard library only, on purpose: the Windows runner already has Python, so the
step needs no build, no binary in the tree and no hash pin for one.

Exit 0 with OK lines on success. Exit 1 with FORCEFAIL and the reason otherwise,
so the caller can report NOTEXECUTED instead of pretending the failure was forced.
"""

import argparse
import sqlite3
import sys


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", required=True, help="path to the trial database")
    ap.add_argument("--sql", required=True, help="one statement to run")
    ap.add_argument("--timeout", type=float, default=20.0, help="seconds to wait for a lock")
    ap.add_argument("--version", action="store_true", help="print the sqlite version and exit")
    a = ap.parse_args()

    if a.version:
        print("OK sqlite=%s python=%s" % (sqlite3.sqlite_version, sys.version.split()[0]))
        return 0

    try:
        cn = sqlite3.connect(a.db, timeout=a.timeout)
        try:
            cur = cn.cursor()
            cur.execute(a.sql)
            if cur.description:
                rows = cur.fetchall()
                print("OK rows=%d" % len(rows))
                for r in rows:
                    print("ROW " + "|".join("" if v is None else str(v) for v in r))
            else:
                cn.commit()
                print("OK affected=%d" % cur.rowcount)
        finally:
            cn.close()
        return 0
    except Exception as e:  # noqa: BLE001 - the reason is the point
        print("FORCEFAIL %s: %s" % (type(e).__name__, e))
        return 1


if __name__ == "__main__":
    sys.exit(main())
