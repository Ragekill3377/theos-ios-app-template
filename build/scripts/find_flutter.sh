#!/bin/sh
# Print the Flutter SDK root. Exits 1 when none is found.
set -eu

for candidate in "${FLUTTER_ROOT:-}" "${HOME}/sdk/flutter" "${HOME}/flutter" "/opt/flutter" "/usr/local/flutter"; do
  if [ -n "$candidate" ] && [ -x "$candidate/bin/flutter" ]; then
    printf '%s\n' "$candidate"
    exit 0
  fi
done

if command -v flutter >/dev/null 2>&1; then
  flutter_bin=$(command -v flutter)
  root=$(CDPATH= cd -- "$(dirname -- "$flutter_bin")/.." && pwd)
  if [ -x "$root/bin/flutter" ]; then
    printf '%s\n' "$root"
    exit 0
  fi
fi

exit 1
