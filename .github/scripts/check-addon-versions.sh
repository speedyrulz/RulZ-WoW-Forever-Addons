#!/usr/bin/env bash
# Fails when files of an addon changed against the base but its "## Version:"
# did not go up, since the installer only offers an update for a higher version.
# Usage: check-addon-versions.sh <base-ref>
set -uo pipefail
base="${1:?usage: check-addon-versions.sh <base-ref>}"
status=0

version_of() { # reads a .toc on stdin
  sed -n 's/^## Version:[[:space:]]*\([^[:space:]]*\).*/\1/p' | tr -d '\r' | head -n 1
}

for dir in addons/*/; do
  name=$(basename "$dir")
  if git diff --quiet "$base"...HEAD -- "$dir"; then
    continue
  fi
  toc="$dir$name.toc"
  new=$(version_of < "$toc")
  old=$(git show "$base:$toc" 2>/dev/null | version_of)
  if [ -z "$old" ]; then
    echo "$name: new addon at $new"
  elif [ "$old" = "$new" ] || [ "$(printf '%s\n%s\n' "$old" "$new" | sort -V | tail -n 1)" != "$new" ]; then
    echo "::error file=$toc::$name changed but its version is still $old (now $new). Raise '## Version:' in $toc."
    status=1
  else
    echo "$name: $old -> $new"
  fi
done
exit $status
