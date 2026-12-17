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
# l511f (Main, 12:25 AM, 18 December): the token that pushed this repository dies at 07:00, so the default route is the deploy key
# over SSH. Passing a remote still works for a one-off, but nothing here depends on the token any more. The key file stays where it
# was generated and is named by POS_PUSH_KEY; it is never written into a URL, a message or a log.
KEY=${POS_PUSH_KEY:-$HOME/.ssh/pos-validation-ofag-pos-windows-test-run}
if [ "$#" -eq 0 ]; then
  exec env GIT_SSH_COMMAND="ssh -i $KEY -o IdentitiesOnly=yes" git push git@github.com:instinct-ahmed-assistant/ofag-pos-windows-test-run.git "HEAD:refs/heads/main"
fi
exec env GIT_SSH_COMMAND="ssh -i $KEY -o IdentitiesOnly=yes" git push "$@"
