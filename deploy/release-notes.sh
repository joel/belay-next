#!/bin/sh
# Prints what CHANGELOG.md says about a version. Fails when the repository does not agree with itself about that version,
# so that a wrong tag stops a release before anything is published.
#   deploy/release-notes.sh 1.0.0
set -eu
cd "$(dirname "$0")/.."

version=${1#v}
fail() {
  echo "$*" >&2
  exit 1
}

grep -Fq "VERSION = \"$version\"" lib/belay/release_info.rb || fail "lib/belay/release_info.rb names another version than $version."
images=$(grep -c 'image: ghcr.io/joel/belay-next:' compose.yaml)
[ "$(grep -cF "image: ghcr.io/joel/belay-next:$version" compose.yaml)" = "$images" ] || fail "compose.yaml names another version than $version."

# A section starts with "## 1.0.0" or "## [1.0.0] - 2027-01-31", and ends at the next one.
notes=$(awk -v version="$version" '/^## / { name = $2; gsub(/[][]/, "", name); found = name == version; next } found' CHANGELOG.md)
[ -n "$notes" ] || fail "CHANGELOG.md says nothing about $version."
echo "$notes"
