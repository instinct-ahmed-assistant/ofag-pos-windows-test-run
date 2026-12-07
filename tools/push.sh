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
exec git push "$@"
