#!/bin/bash
# Diagnoses missing, incompatible or optional dependencies for the Linux iOS build.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/paths.sh"

FAILURES=0
WARNINGS=0
OPTIONAL_MISSING=0

section() { printf '\n%s\n' "=== $* ==="; }
ok() { printf '  [ OK ]   %s\n' "$*"; }
fail() { printf '  [FAIL]   %s\n' "$*"; FAILURES=$((FAILURES + 1)); }
warn() { printf '  [WARN]   %s\n' "$*"; WARNINGS=$((WARNINGS + 1)); }
note() { printf '  [INFO]   %s\n' "$*"; }
optional() {
  if command -v "$1" >/dev/null 2>&1; then ok "$1: $(command -v "$1")"; else printf '  [OPT]    %s not found (optional)\n' "$1"; OPTIONAL_MISSING=$((OPTIONAL_MISSING + 1)); fi
}

section "Host environment"
DISTRO=$( (. /etc/os-release 2>/dev/null && printf '%s %s' "${NAME:-Linux}" "${VERSION_ID:-}") || uname -s)
note "Distribution: $DISTRO"
note "Architecture: $(uname -m)"
note "Kernel: $(uname -r)"
if grep -qi microsoft /proc/version 2>/dev/null || grep -qi wsl /proc/version 2>/dev/null; then
  ok "Running under WSL2"
else
  note "Not running under WSL (native Linux host)"
fi
case "$(uname -m)" in
  x86_64|aarch64|arm64) ok "Host architecture is supported" ;;
  *) fail "Unsupported host architecture: $(uname -m)" ;;
esac

section "Required host tools"
for tool in git python3 curl tar xz unzip zip rsync; do
  if command -v "$tool" >/dev/null 2>&1; then ok "$tool: $(command -v "$tool")"; else fail "Missing required command: $tool"; fi
done
if python3 -c 'import yaml' >/dev/null 2>&1; then
  ok "Python PyYAML: $(python3 -c 'import yaml; print(yaml.__version__)')"
else
  fail "Python module PyYAML missing (sudo apt-get install python3-yaml)"
fi
optional clang
optional clang++
optional cmake
optional ninja

section "Theos"
if [ -n "$THEOS_PATH" ]; then
  ok "Theos: $THEOS_PATH"
  THEOS_REV=$(git -C "$THEOS_PATH" log -1 --format='%h %s' 2>/dev/null || echo unknown)
  note "Revision: $THEOS_REV"
  [ -f "$THEOS_PATH/makefiles/common.mk" ] && ok "Theos makefiles present" || fail "Theos makefiles missing"
  [ -f "$THEOS_PATH/makefiles/package/ipa.mk" ] && ok "Theos IPA packaging support present" || fail "Theos does not support PACKAGE_FORMAT=ipa"
  LIDID="$THEOS_PATH/toolchain/linux/iphone/bin/ldid"
  if [ -x "$LIDID" ]; then ok "ldid: $LIDID"; else warn "ldid not found at $LIDID; ad-hoc signing will be skipped"; fi
else
  fail "Theos not found. Install it (https://theos.dev/docs/installation) or set THEOS=/path/to/theos"
fi

SDK_DIR="${THEOS_PATH:+$THEOS_PATH/sdks/iPhoneOS$SDK_VERSION.sdk}"
if [ -n "$SDK_DIR" ] && [ -d "$SDK_DIR" ]; then
  ok "iOS SDK: $SDK_DIR"
  if [ -f "$SDK_DIR/SDKSettings.json" ] || [ -f "$SDK_DIR/SDKSettings.plist" ]; then ok "SDK settings metadata present"; else warn "SDK settings metadata missing"; fi
  [ -d "$SDK_DIR/System/Library/Frameworks/UIKit.framework" ] && ok "UIKit headers present in SDK" || fail "UIKit.framework missing from SDK"
  [ -d "$SDK_DIR/usr/include/c++/v1" ] && ok "libc++ headers present in SDK" || warn "libc++ headers missing from SDK; C++20 compilation may fail"
else
  fail "iPhoneOS$SDK_VERSION.sdk not found in Theos. Run: make setup (or install the SDK manually)"
fi

section "Hikari LLVM toolchain"
if [ -n "$HIKARI_BIN_DIR" ] && [ -x "$HIKARI_BIN_DIR/clang" ]; then
  CLANG_VERSION=$("$HIKARI_BIN_DIR/clang" --version 2>/dev/null | head -1)
  ok "clang: $HIKARI_BIN_DIR/clang"
  note "$CLANG_VERSION"
  if printf '%s' "$CLANG_VERSION" | grep -q 'version 20\.'; then
    ok "Hikari is LLVM 20.x"
  else
    fail "Hikari clang is not LLVM 20.x: $CLANG_VERSION"
  fi
  [ -x "$HIKARI_BIN_DIR/clang++" ] && ok "clang++ available" || fail "Hikari clang++ missing"
  [ -x "$HIKARI_BIN_DIR/ld64.lld" ] && ok "Mach-O linker ld64.lld available" || fail "Hikari ld64.lld missing"
  HIKARI_ROOT=$(CDPATH= cd -- "$HIKARI_BIN_DIR/.." && pwd)
  COMPAT_DIR="$HIKARI_ROOT/lib/host-compat"
  if LD_LIBRARY_PATH="$COMPAT_DIR:${LD_LIBRARY_PATH:-}" "$HIKARI_BIN_DIR/ld64.lld" --version >/dev/null 2>&1; then
    ok "ld64.lld executes ($(LD_LIBRARY_PATH="$COMPAT_DIR:${LD_LIBRARY_PATH:-}" "$HIKARI_BIN_DIR/ld64.lld" --version 2>/dev/null | head -1))"
  else
    fail "ld64.lld cannot execute. Run: make setup"
  fi

  if [ -n "${SDK_DIR:-}" ] && [ -d "$SDK_DIR" ]; then
    TMP=$(mktemp -d)
    cat > "$TMP/a.c" <<'EOF'
int at_smoke_c(int value) { return value * 2; }
EOF
    cat > "$TMP/b.cpp" <<'EOF'
#include <string>
#include <vector>
extern "C" int at_smoke_cpp() { std::vector<std::string> v{"a", "b"}; return static_cast<int>(v.size()); }
EOF
    cat > "$TMP/c.m" <<'EOF'
#import <Foundation/Foundation.h>
int at_smoke_objc(void) { return (int)[@"ok" length]; }
EOF
    cat > "$TMP/d.mm" <<'EOF'
#import <Foundation/Foundation.h>
#include <string>
extern "C" int at_smoke_c(int value);
extern "C" int at_smoke_cpp(void);
extern "C" int at_smoke_objc(void);
extern "C" int at_smoke_objcxx(void) { std::string s = "objcxx"; return (int)s.size(); }
int main(int argc, char **argv) {
  @autoreleasepool { return at_smoke_objc() + at_smoke_objcxx() + at_smoke_cpp() + at_smoke_c(argc); }
}
EOF
    export PATH="$HIKARI_BIN_DIR:$PATH"
    export LD_LIBRARY_PATH="$COMPAT_DIR:${LD_LIBRARY_PATH:-}"
    smoke_log="$TMP/smoke.log"
    smoke_ok=1
    {
      "$HIKARI_BIN_DIR/clang" -target "arm64-apple-ios$DEPLOYMENT_TARGET" -isysroot "$SDK_DIR" -c "$TMP/a.c" -o "$TMP/a.o" &&
      "$HIKARI_BIN_DIR/clang++" -std=c++20 -target "arm64-apple-ios$DEPLOYMENT_TARGET" -isysroot "$SDK_DIR" -c "$TMP/b.cpp" -o "$TMP/b.o" &&
      "$HIKARI_BIN_DIR/clang" -fobjc-arc -target "arm64-apple-ios$DEPLOYMENT_TARGET" -isysroot "$SDK_DIR" -c "$TMP/c.m" -o "$TMP/c.o" &&
      "$HIKARI_BIN_DIR/clang++" -std=c++20 -fobjc-arc -target "arm64-apple-ios$DEPLOYMENT_TARGET" -isysroot "$SDK_DIR" -c "$TMP/d.mm" -o "$TMP/d.o" &&
      "$HIKARI_BIN_DIR/clang++" -target "arm64-apple-ios$DEPLOYMENT_TARGET" -isysroot "$SDK_DIR" -framework Foundation -framework UIKit -fuse-ld=lld "$TMP/a.o" "$TMP/b.o" "$TMP/c.o" "$TMP/d.o" -o "$TMP/smoke"
    } >"$smoke_log" 2>&1 || smoke_ok=0
    if [ "$smoke_ok" = 1 ] && [ -f "$TMP/smoke" ]; then
      headers=$("$HIKARI_BIN_DIR/llvm-objdump" --macho --private-headers "$TMP/smoke" 2>/dev/null || true)
      if printf '%s' "$headers" | grep -q 'ARM64' && printf '%s' "$headers" | grep -q 'EXECUTE'; then
        ok "C, C++20, Objective-C, Objective-C++ compile and link to an ARM64 Mach-O executable"
      else
        fail "Smoke-test link did not produce an ARM64 Mach-O executable"
      fi
      if "$HIKARI_BIN_DIR/llvm-objdump" --macho --dylibs-used "$TMP/smoke" 2>/dev/null | grep -q 'Foundation.framework'; then
        ok "Smoke-test executable resolves Apple frameworks through the iOS SDK"
      else
        warn "Smoke-test executable does not list Foundation.framework"
      fi
    else
      fail "Native toolchain smoke test failed (C/C++20/ObjC/ObjC++)"
      tail -8 "$smoke_log" | sed 's/^/           /'
    fi
    rm -rf "$TMP"
  fi
else
  fail "Hikari toolchain not found. Run: make setup"
fi

section "Flutter SDK"
if [ -n "$FLUTTER_SDK" ] && [ -x "$FLUTTER_SDK/bin/flutter" ]; then
  ok "Flutter SDK: $FLUTTER_SDK"
  FLUTTER_VERSION_OUT=$("$FLUTTER_SDK/bin/flutter" --version 2>/dev/null | head -1)
  note "$FLUTTER_VERSION_OUT"
  if printf '%s' "$FLUTTER_VERSION_OUT" | grep -q "Flutter $FLUTTER_VERSION "; then
    ok "Flutter version matches pinned $FLUTTER_VERSION"
  else
    warn "Flutter version differs from pinned $FLUTTER_VERSION"
  fi
  for required_path in \
    "bin/cache/dart-sdk/bin/dart" \
    "bin/cache/dart-sdk/bin/dartaotruntime" \
    "bin/cache/dart-sdk/bin/snapshots/frontend_server_aot.dart.snapshot" \
    "bin/cache/artifacts/engine/common/flutter_patched_sdk_product" \
    "bin/cache/artifacts/engine/linux-x64/impellerc" \
    "bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf"; do
    if [ -e "$FLUTTER_SDK/$required_path" ]; then ok "Flutter: $required_path"; else fail "Flutter component missing: $required_path"; fi
  done
else
  fail "Flutter SDK not found. Run: make setup or set FLUTTER_ROOT"
fi

section "Flutter iOS engine and AOT compiler (Linux-hosted)"
ENGINE_FRAMEWORK="$CACHE_ROOT/flutter-engine/$FLUTTER_ENGINE_HASH/ios-release/Flutter.xcframework/ios-arm64/Flutter.framework"
if [ -f "$ENGINE_FRAMEWORK/Flutter" ] && [ -f "$ENGINE_FRAMEWORK/Info.plist" ]; then
  ok "Flutter.framework (ios-arm64): $ENGINE_FRAMEWORK"
  if grep -q "$FLUTTER_ENGINE_HASH" "$ENGINE_FRAMEWORK/Info.plist"; then
    ok "Flutter.framework engine revision matches the Flutter SDK"
  else
    fail "Flutter.framework engine revision does not match $FLUTTER_ENGINE_HASH"
  fi
  FRAMEWORK_HEADERS=$([ -n "$HIKARI_BIN_DIR" ] && "$HIKARI_BIN_DIR/llvm-objdump" --macho --private-headers "$ENGINE_FRAMEWORK/Flutter" 2>/dev/null || true)
  if printf '%s' "$FRAMEWORK_HEADERS" | grep -q 'ARM64'; then
    ok "Flutter.framework/Flutter is an ARM64 Mach-O dylib"
  else
    fail "Flutter.framework/Flutter is not a valid ARM64 Mach-O dylib"
  fi
else
  fail "Flutter iOS engine artifacts missing. Run: make setup"
fi
GEN_SNAPSHOT="$CACHE_ROOT/gen_snapshot/$GEN_SNAPSHOT_VERSION/gen_snapshot"
if [ -x "$GEN_SNAPSHOT" ]; then
  ok "Linux gen_snapshot: $GEN_SNAPSHOT"
  if "$GEN_SNAPSHOT" --version >/dev/null 2>&1; then ok "gen_snapshot executes on this host"; else fail "gen_snapshot cannot execute on this host"; fi
else
  fail "Linux gen_snapshot for Flutter $GEN_SNAPSHOT_VERSION missing. Run: make setup"
fi

section "Project configuration and packaging"
if [ -f "$PROJECT_ROOT/Makefile" ]; then
  FIRST=$(sed -n '1p' "$PROJECT_ROOT/Makefile")
  SECOND=$(sed -n '2p' "$PROJECT_ROOT/Makefile")
  [ "$FIRST" = "PACKAGE_FORMAT = ipa" ] && ok "Makefile line 1: PACKAGE_FORMAT = ipa" || fail "Makefile line 1 must be exactly: PACKAGE_FORMAT = ipa"
  [ "$SECOND" = "ARCHS = arm64" ] && ok "Makefile line 2: ARCHS = arm64" || fail "Makefile line 2 must be exactly: ARCHS = arm64"
fi
note "App: $DISPLAY_NAME ($APP_NAME) $APP_VERSION+$BUILD_NUMBER"
note "Bundle ID: $BUNDLE_ID"
note "Deployment target: iOS $DEPLOYMENT_TARGET+, SDK $SDK_VERSION"
if [ -f "$PROJECT_ROOT/control" ]; then
  if grep -qx "Package: $BUNDLE_ID" "$PROJECT_ROOT/control" && grep -qx "Version: $APP_VERSION" "$PROJECT_ROOT/control"; then
    ok "control matches config/app.mk"
  else
    warn "control is out of sync with config/app.mk; run: make setup"
  fi
else
  fail "control file missing (required by Theos IPA packaging)"
fi
note "Signing: this pipeline produces an unsigned IPA with an ldid ad-hoc signed executable."
note "Signing: it does not create App Store or development provisioning signatures."

section "Summary"
if [ "$FAILURES" -eq 0 ]; then
  printf '  Doctor found no blocking problems. %d warning(s), %d optional dependency(ies) missing.\n' "$WARNINGS" "$OPTIONAL_MISSING"
  exit 0
else
  printf '  Doctor found %d blocking problem(s) and %d warning(s). Fix the [FAIL] items above.\n' "$FAILURES" "$WARNINGS"
  exit 1
fi
