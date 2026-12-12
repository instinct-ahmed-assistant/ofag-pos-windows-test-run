#!/usr/bin/env bash
# l504j: a pin is only a pin if the served bytes are checked, and the served NAME is part of the pin.
# On 12 December the release upload attached the candidate as "1-POS-l504j-...zip" and only a rename in the page made the
# asset carry its pinned name. A publish that ends with the wrong name makes every later sha256 pin unreadable, so this
# gate asks the unauthenticated URL for the bytes and the API for the name, and fails on any disagreement.
# Usage:
#   verify-release-asset.sh --repo owner/name --tag l504j-candidate --name POS-l504j-....zip --size 5271716 --sha256 47f685a3...
# Exit 0 only when: HTTP 200, served bytes == --size, sha256(served bytes) == --sha256, and the release's asset list holds
# exactly one asset whose name equals --name with that size. Anything unreadable is a failure, never a pass.
set -u
repo=""; tag=""; name=""; size=""; sha=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) repo="$2"; shift 2;;
    --tag) tag="$2"; shift 2;;
    --name) name="$2"; shift 2;;
    --size) size="$2"; shift 2;;
    --sha256) sha="$2"; shift 2;;
    *) echo "FAIL verify-release-asset: unknown argument $1"; exit 2;;
  esac
done
for v in repo tag name size sha; do
  if [ -z "${!v}" ]; then echo "FAIL verify-release-asset: --$v is required"; exit 2; fi
done
fails=0
tmp="$(mktemp)"
code="$(curl -sS -L -o "$tmp" -w '%{http_code}' "https://github.com/$repo/releases/download/$tag/$name" 2>/dev/null)"
got="$(wc -c < "$tmp" | tr -d ' ')"
gotsha="$(sha256sum "$tmp" | cut -d' ' -f1)"
rm -f "$tmp"
if [ "$code" != "200" ]; then echo "FAIL verify-release-asset: GET of $tag/$name answered HTTP $code"; fails=$((fails+1)); fi
if [ "$got" != "$size" ]; then echo "FAIL verify-release-asset: served $got bytes, pinned $size"; fails=$((fails+1)); fi
if [ "$gotsha" != "$sha" ]; then echo "FAIL verify-release-asset: served sha256 $gotsha, pinned $sha"; fails=$((fails+1)); fi
api="$(curl -sS "https://api.github.com/repos/$repo/releases/tags/$tag" 2>/dev/null)"
names="$(printf '%s' "$api" | jq -r '.assets[]?.name' 2>/dev/null)"
if [ -z "$names" ]; then
  echo "FAIL verify-release-asset: the API returned no asset list for $tag, so the served name was not checked"; fails=$((fails+1))
else
  if ! printf '%s\n' "$names" | grep -Fxq "$name"; then
    echo "FAIL verify-release-asset: the release holds [$(printf '%s' "$names" | tr '\n' ' ')] and none is exactly $name"; fails=$((fails+1))
  fi
  count="$(printf '%s\n' "$names" | grep -c .)"
  if [ "$count" != "1" ]; then echo "FAIL verify-release-asset: the release holds $count assets, and this gate reads a single-asset release"; fails=$((fails+1)); fi
fi
if [ "$fails" -gt 0 ]; then echo "RESULT verify-release-asset fails=$fails notexecuted=0"; exit 1; fi
echo "PASS verify-release-asset: $tag/$name HTTP 200, $got bytes, sha256 $gotsha, and the API lists that exact name once"
echo "RESULT verify-release-asset fails=0 notexecuted=0"
exit 0
