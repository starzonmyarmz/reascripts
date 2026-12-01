#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
script="Rendering/ReaScripts.lua"

if [[ ${1:-} == --check ]]; then
  grep -q '^-- @version ' "$script" || { echo "pre-release: $script has no @version line" >&2; exit 1; }
  grep -q '^-- @changelog' "$script" || { echo "pre-release: $script has no @changelog line" >&2; exit 1; }
  exit 0
fi

version=${1:?usage: scripts/pre-release.sh X.Y.Z}
notes=$(scripts/changelog-notes "$version" | sed -e 's/^/--   /' -e 's/[[:space:]]*$//')
[[ -n $notes ]] || { echo "pre-release: no changelog notes for $version" >&2; exit 1; }

NOTES="$notes" VERSION="$version" awk '
  /^-- @version / { print "-- @version " ENVIRON["VERSION"]; next }
  /^-- @changelog/ { print; print ENVIRON["NOTES"]; skip = 1; next }
  skip && /^--   / { next }
  skip && /^--$/ { next }
  { skip = 0; print }
' "$script" >"$script.tmp"
mv "$script.tmp" "$script"
