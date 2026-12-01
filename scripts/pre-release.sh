#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

packages=()
while IFS= read -r -d '' file; do
  grep -q '^-- @version ' "$file" && packages+=("$file")
done < <(git ls-files -z --cached --others --exclude-standard -- ':(glob)*/*.lua' ':(exclude)tests' ':(exclude)tools')
((${#packages[@]})) || { echo "pre-release: no script in a category folder has an @version line" >&2; exit 1; }

if [[ ${1:-} == --check ]]; then
  for script in "${packages[@]}"; do
    grep -q '^-- @changelog' "$script" || { echo "pre-release: $script has no @changelog line" >&2; exit 1; }
  done
  exit 0
fi

version=${1:?usage: scripts/pre-release.sh X.Y.Z}
notes=$(scripts/changelog-notes "$version" | sed \
  -e 's/^#\{1,6\} *\(.*[^ ]\) *$/\1:/' \
  -e 's/\*\*//g' \
  -e 's/`//g' \
  -e 's/\[\([^]]*\)\]([^)]*)/\1/g' \
  -e 's/^/--   /' \
  -e 's/[[:space:]]*$//')
[[ -n $notes ]] || { echo "pre-release: no changelog notes for $version" >&2; exit 1; }

for script in "${packages[@]}"; do
  NOTES="$notes" VERSION="$version" awk '
    /^-- @version / { print "-- @version " ENVIRON["VERSION"]; next }
    /^-- @changelog/ { print; print ENVIRON["NOTES"]; skip = 1; next }
    skip && /^--   / { next }
    skip && /^--$/ { next }
    { skip = 0; print }
  ' "$script" >"$script.tmp"
  mv "$script.tmp" "$script"
done
