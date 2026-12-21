#!/bin/sh
# Print the Hikari toolchain bin directory. Exits 1 when none is found.
# Usage: find_hikari.sh [theos-path]
set -eu

theos_path="${1:-${THEOS:-}}"

is_hikari_bin() {
  [ -n "$1" ] && [ -x "$1/clang" ] && [ -x "$1/clang++" ] && [ -x "$1/ld64.lld" ]
}

for candidate in "${HIKARI_BIN:-}" "${HIKARI_PATH:-}"; do
  if is_hikari_bin "$candidate"; then
    printf '%s\n' "$candidate"
    exit 0
  fi
done

# Search Theos toolchains first, then common local install locations.
for base in "${theos_path:+$theos_path/toolchain}" "${HOME}/.local/opt" "${HOME}/tools" "${HOME}/sdk"; do
  [ -n "$base" ] || continue
  for candidate in "$base"/hikari*/bin "$base"/Hikari*/bin "$base"/Hikari-*/bin "$base"/*/hikari*/bin "$base"/*/Hikari*/bin; do
    if is_hikari_bin "$candidate"; then
      printf '%s\n' "$candidate"
      exit 0
    fi
  done
done

exit 1
