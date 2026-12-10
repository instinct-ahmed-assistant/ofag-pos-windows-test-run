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
head=$(git rev-parse HEAD)
set +e
git -c core.hooksPath=.githooks push "https://x-access-token:$pat@github.com/$slug.git" "$@"
rc=$?
set -e
# l504 (Main, 5:53 PM): a push that comes back has already uploaded its objects. If the ref is then refused - the Internal Server
# Error on 10 December did exactly that twice - those objects stay on the server with nothing pointing at them, and GitHub keeps
# serving them by sha: commit 0325e9d is one, an older draft of publish-run-log.yml with the blocked values written out in the
# clear at line 66, still fetchable weeks after the file on main was cleaned. So every push now says what the remote holds
# afterwards, and a failed one says the orphan risk out loud instead of exiting quietly.
rem=$(git ls-remote "https://x-access-token:$pat@github.com/$slug.git" "refs/heads/$dest" | awk '{print $1}')
if [ "$rc" -eq 0 ]; then
  if [ "$rem" = "$head" ]; then
    echo "PUSH GUARD: pushed $head to $dest; the remote head is that same sha"
  else
    echo "PUSH GUARD: the push returned 0 but $dest is at ${rem:-nothing}, not $head - do not treat this as landed"
    exit 1
  fi
else
  code=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $pat" "https://api.github.com/repos/$slug/commits/$head" || echo 000)
  echo "PUSH GUARD: the push failed (exit $rc) and nothing on $dest moved; it is at ${rem:-nothing}."
  echo "PUSH GUARD: ORPHAN RISK for $head - its objects were uploaded before the ref was refused, and the commits API answers $code for that sha. A 200 there with the sha not reachable from $dest means GitHub is serving an orphan commit, and only a purge removes it: push the same sha again once the server recovers, so it becomes reachable instead of orphaned."
  exit "$rc"
fi
