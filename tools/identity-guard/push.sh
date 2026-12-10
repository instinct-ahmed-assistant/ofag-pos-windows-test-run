#!/bin/sh
# The only way this repository leaves this machine.
#
# core.hooksPath is forced to /dev/null for every git command in this environment, so a hook cannot be the net here: this
# reads the commits that are about to go out, refuses the push if any blob in them carries a blocked value, and only then
# pushes. It also holds the hook path itself, so a commit made through it runs the staged check too.
#
# Usage: tools/identity-guard/push.sh [refspec ...]     (default: HEAD:main)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git rev-parse --show-toplevel)
cd "$repo"
[ "$#" -gt 0 ] || set -- HEAD:main
dest=${DEST:-main}
remote=${REMOTE:-origin}
slug=$(git config --get "remote.$remote.url" | sed -e 's#.*github\.com[/:]##' -e 's#\.git$##')
pat=${GH_PAT:-$(cat "${GH_PAT_FILE:-/home/sandbox/.vault/github-pat-sandbox-git-927aaf/password}")}
git fetch -q "$remote" "+refs/heads/$dest:refs/remotes/$remote/$dest"
python3 "$here/scan-objects.py" "$remote/$dest..HEAD" || { echo "PUSH GUARD: refused, nothing was pushed"; exit 1; }
if ! git diff --cached --quiet; then
  python3 "$here/staged-check.py" || { echo "PUSH GUARD: refused, nothing was pushed"; exit 1; }
fi
git -c core.hooksPath=.githooks push "https://x-access-token:$pat@github.com/$slug.git" "$@"
