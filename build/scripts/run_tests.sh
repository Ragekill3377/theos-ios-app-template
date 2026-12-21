#!/bin/bash
# Builds the native core for the Linux host and runs native + Dart/FFI tests.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/paths.sh"

[ -n "$FLUTTER_SDK" ] || die "Flutter SDK not found. Run: make setup"
# Use the host system compiler explicitly: Hikari is an iOS cross compiler.
HOST_CC="${HOST_CC:-/usr/bin/clang}"
HOST_CXX="${HOST_CXX:-/usr/bin/clang++}"
if [ ! -x "$HOST_CC" ]; then HOST_CC=$(command -v clang || true); fi
if [ ! -x "$HOST_CXX" ]; then HOST_CXX=$(command -v clang++ || true); fi
[ -n "$HOST_CC" ] && [ -x "$HOST_CC" ] || die "Host clang is required to build the test library (set HOST_CC)."
[ -n "$HOST_CXX" ] && [ -x "$HOST_CXX" ] || die "Host clang++ is required to build the test library (set HOST_CXX)."

HOST_DIR="$PROJECT_ROOT/build/host"
mkdir -p "$HOST_DIR"

say "Building host native library with $HOST_CC"
"$HOST_CC" -std=c17 -fPIC -O2 -Wall -Wextra -I"$PROJECT_ROOT/native/include" -c "$PROJECT_ROOT/native/src/at_c.c" -o "$HOST_DIR/at_c.o"
"$HOST_CXX" -std=c++20 -fPIC -O2 -Wall -Wextra -I"$PROJECT_ROOT/native/include" -c "$PROJECT_ROOT/native/src/at_json.cpp" -o "$HOST_DIR/at_json.o"
"$HOST_CXX" -std=c++20 -fPIC -O2 -Wall -Wextra -I"$PROJECT_ROOT/native/include" -c "$PROJECT_ROOT/native/src/at_text.cpp" -o "$HOST_DIR/at_text.o"
# Link with clang++ so the C++ runtime is linked into the host test library.
"$HOST_CXX" -shared -o "$HOST_DIR/libatnative.so" "$HOST_DIR/at_c.o" "$HOST_DIR/at_json.o" "$HOST_DIR/at_text.o"

say "Running native C/C++ tests"
"$HOST_CXX" -std=c++20 -O2 -Wall -Wextra -I"$PROJECT_ROOT/native/include" \
  "$PROJECT_ROOT/tests/native/native_tests.cpp" "$HOST_DIR/at_c.o" "$HOST_DIR/at_json.o" "$HOST_DIR/at_text.o" \
  -o "$HOST_DIR/native_tests"
"$HOST_DIR/native_tests"

say "Running Dart and Flutter tests"
export PATH="$FLUTTER_SDK/bin:$PATH"
cd "$PROJECT_ROOT/app"
AT_NATIVE_LIB="$HOST_DIR/libatnative.so" flutter test --dart-define=AT_NATIVE_LIB="$HOST_DIR/libatnative.so" "$@"
