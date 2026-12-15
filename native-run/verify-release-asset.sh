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
# The asset list is read with a token. An anonymous call to api.github.com is rate limited per IP, and on a shared runner
# it can answer with no asset list at all - which on 12 December read as "the release holds nothing" and failed a release
# that was perfectly fine. A missing token is a named failure here, never a quiet fall back to the anonymous call.
tok="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
if [ -z "$tok" ]; then
  echo "FAIL verify-release-asset: no token in GH_TOKEN or GITHUB_TOKEN, so the release's asset list cannot be read reliably. An anonymous call can come back with no assets at all and this check would call that a release problem"; exit 2
fi
api="$(curl -sS -H "Authorization: Bearer $tok" -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$repo/releases/tags/$tag" 2>/dev/null)"
names="$(printf '%s' "$api" | jq -r '.assets[]?.name' 2>/dev/null)"
if [ -z "$names" ]; then
  echo "FAIL verify-release-asset: the authenticated API returned no asset list for $tag (message: $(printf '%s' "$api" | jq -r '.message // "none"' 2>/dev/null)), so the served name was not checked"; fails=$((fails+1))
else
  pinned_count="$(printf '%s\n' "$names" | grep -Fxc "$name" || true)"
  if [ "$pinned_count" != "1" ]; then
    echo "FAIL verify-release-asset: the pinned name $name appears $pinned_count times in the release's assets, and it must appear exactly once. Assets: [$(printf '%s' "$names" | tr '\n' ' ')]"; fails=$((fails+1))
  fi
  # A release that has been aliased carries the stable name beside the candidate, so a second asset is expected - but only
  # that one, and only with the candidate's own size. Anything else is an asset nobody pinned.
  others="$(printf '%s\n' "$names" | grep -Fxv "$name" | grep -c . || true)"
  if [ "$others" -gt 0 ]; then
    # A promoted release carries four assets, not two: the candidate, the stable name, and the manifest the app reads
    # with its signature. All four are expected; a fifth name is not. (Until l505n this only allowed the first two, and
    # it failed the first promoted release for carrying exactly what the promotion procedure puts there.)
    # l508n (Main, 2:10 PM, 15 December): the probe trio is deliberate on every candidate release, so a check that accepts
    # only the candidate, the stable name and the manifest is red on every release that carries a probe, which is all of
    # them. The three probe names are known auxiliary assets beside the candidate; anything else is still an asset nobody pinned.
    extra="$(printf '%s\n' "$names" | grep -Fxv "$name" | grep -Fxv 'POS-TRIAL-win-x64.zip' | grep -Fxv 'update.json' | grep -Fxv 'update.json.sig' | grep -Fxv 'POS-PROBE-update-target.zip' | grep -Fxv 'update-probe.json' | grep -Fxv 'update-probe.json.sig' | grep -c . || true)"
    if [ "$extra" -gt 0 ]; then
      echo "FAIL verify-release-asset: the release holds assets that are not the pinned candidate, POS-TRIAL-win-x64.zip, update.json, update.json.sig or the probe trio (POS-PROBE-update-target.zip, update-probe.json, update-probe.json.sig): [$(printf '%s\n' "$names" | grep -Fxv "$name" | grep -Fxv 'POS-TRIAL-win-x64.zip' | grep -Fxv 'update.json' | grep -Fxv 'update.json.sig' | grep -Fxv 'POS-PROBE-update-target.zip' | grep -Fxv 'update-probe.json' | grep -Fxv 'update-probe.json.sig' | tr '\n' ' ')]"; fails=$((fails+1))
    fi
    # The manifest is what the app actually reads, so when it is there it has to describe this candidate and no other.
    if printf '%s\n' "$names" | grep -Fxq 'update.json'; then
      man_url="https://github.com/$repo/releases/download/$tag/update.json"
      curl -sS -L -o "$tmp.manifest" "$man_url" 2>/dev/null || true
      man_sha="$(jq -r '.sha256 // empty' "$tmp.manifest" 2>/dev/null)"
      man_size="$(jq -r '.size // empty' "$tmp.manifest" 2>/dev/null)"
      man_ver="$(jq -r '.version // empty' "$tmp.manifest" 2>/dev/null)"
      if [ "$man_sha" != "$sha" ] || [ "$man_size" != "$size" ]; then
        echo "FAIL verify-release-asset: update.json on $tag names sha256 $man_sha and size $man_size, but the pinned candidate is $sha / $size - the manifest the app reads describes different bytes than the link serves"; fails=$((fails+1))
      else
        echo "PASS verify-release-asset: update.json names this candidate ($man_sha, $man_size bytes, version $man_ver)"
      fi
      if ! printf '%s\n' "$names" | grep -Fxq 'update.json.sig'; then
        echo "FAIL verify-release-asset: $tag carries update.json but no update.json.sig, so the app would refuse the manifest it reads"; fails=$((fails+1))
      fi
    fi
    if printf '%s\n' "$names" | grep -Fxq 'POS-TRIAL-win-x64.zip'; then
      alias_size="$(printf '%s' "$api" | jq -r '.assets[] | select(.name=="POS-TRIAL-win-x64.zip") | .size' 2>/dev/null)"
      if [ "$alias_size" != "$size" ]; then
        echo "FAIL verify-release-asset: POS-TRIAL-win-x64.zip on this release is $alias_size bytes and the pinned candidate is $size, so the stable name does not carry the candidate's bytes"; fails=$((fails+1))
      fi
    fi
  fi
fi
if [ "$fails" -gt 0 ]; then echo "RESULT verify-release-asset fails=$fails notexecuted=0"; exit 1; fi
echo "PASS verify-release-asset: $tag/$name HTTP 200, $got bytes, sha256 $gotsha, and the API lists that exact name once"
echo "RESULT verify-release-asset fails=0 notexecuted=0"
exit 0
