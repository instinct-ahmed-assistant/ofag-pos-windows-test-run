#!/bin/sh
# The only way a commit in this repository is pushed.
#
# It parses every workflow file first and refuses the push if one does not
# parse, printing file, line and column: GitHub refuses a workflow file whole,
# the run record gets zero jobs and 0.0s, and nothing dispatches until someone
# notices (commit 8abeb13 did exactly that for seven minutes).
#
# .githooks/pre-push runs the same gate, but hooks are disabled in some
# environments (core.hooksPath=/dev/null here), so the gate is enforced here
# and again in .github/workflows/yaml-gate.yml on every push.
set -e
root=$(git rev-parse --show-toplevel)
python3 "$root/tools/yaml-gate.py" "$root"
# The brace gate runs here for the same reason: a .ps1 whose braces do not balance dies in the run's parse gate twenty
# seconds in, so a dispatch is spent on a syntax error instead of on the program (l511f, 17 December).
python3 "$root/tools/ps-brace-gate.py" "$root"
# The identity guard runs here, before the push. It used to run only as a workflow on push, which
# meant the bytes landed publicly first and the workflow failed second: that is a report, not a guard.
# Exit 2 (nothing scanned) is a refusal too: an empty scan is not a pass.
if ! python3 "$root/tools/identity-guard/scan.py" "$root"; then
  echo "IDENTITY GUARD: refusing the push. A blob in this history carries a value that must never be public." >&2
  exit 1
fi
exec git push "$@"
