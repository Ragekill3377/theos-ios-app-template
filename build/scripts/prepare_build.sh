#!/bin/bash
# Runs before Theos compiles the native sources. Builds all Flutter outputs.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/paths.sh"

[ -n "$THEOS_PATH" ] || die "Theos not found. Run: make setup"
[ -n "$HIKARI_BIN_DIR" ] || die "Hikari toolchain not found. Run: make setup"
[ -n "$FLUTTER_SDK" ] || die "Flutter SDK not found. Run: make setup"
[ -d "$THEOS_PATH/sdks/iPhoneOS$SDK_VERSION.sdk" ] || die "iOS SDK $SDK_VERSION missing. Run: make setup"

HIKARI_ROOT=$(CDPATH= cd -- "$HIKARI_BIN_DIR/.." && pwd)
COMPAT_DIR="$HIKARI_ROOT/lib/host-compat"
if [ -d "$COMPAT_DIR" ]; then
  export LD_LIBRARY_PATH="$COMPAT_DIR:${LD_LIBRARY_PATH:-}"
fi
export PATH="$FLUTTER_SDK/bin:$HIKARI_BIN_DIR:$PATH"

if ! "$HIKARI_BIN_DIR/clang" --version 2>/dev/null | head -1 | grep -q 'version 20\.'; then
  warn "Hikari clang is not LLVM 20.x: $("$HIKARI_BIN_DIR/clang" --version 2>/dev/null | head -1)"
fi
if ! LD_LIBRARY_PATH="$COMPAT_DIR" "$HIKARI_BIN_DIR/ld64.lld" --version >/dev/null 2>&1; then
  die "The Mach-O linker ld64.lld cannot run. Run: make setup"
fi

python3 "$PROJECT_ROOT/build/scripts/flutter_build.py"

# Keep the Theos control file in sync with config/app.mk for future invocations.
python3 - "$PROJECT_ROOT" <<'PY'
import os, sys
from pathlib import Path
root = Path(sys.argv[1])
content = f"""Package: {os.environ['BUNDLE_ID']}
Name: {os.environ['DISPLAY_NAME']}
Version: {os.environ['APP_VERSION']}
Architecture: iphoneos-arm64
Description: General-purpose Flutter + native iOS application template built with Theos.
Maintainer: Ragekill3377
Author: Ragekill3377
Section: Applications
"""
(root / "control").write_text(content, encoding="utf-8")
PY
