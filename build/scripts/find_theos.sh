#!/bin/sh
# Print the path to a valid Theos installation. Exits 1 when none is found.
set -eu

for candidate in "${THEOS:-}" "${HOME}/theos" "/opt/theos" "/usr/local/theos" "/usr/share/theos"; do
  if [ -n "$candidate" ] && [ -f "$candidate/makefiles/common.mk" ]; then
    printf '%s\n' "$candidate"
    exit 0
  fi
done

exit 1
