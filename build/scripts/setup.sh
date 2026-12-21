#!/bin/bash
# Installs or verifies the Linux build dependencies for the template.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/paths.sh"

check_command() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

download() {
  local url="$1" output="$2" expected="${3:-}"
  mkdir -p "$(dirname "$output")"
  if [ -f "$output" ] && [ -n "$expected" ]; then
    if [ "$(sha256_file "$output")" = "$expected" ]; then
      say "Using cached $(basename "$output")"
      return 0
    fi
    warn "Cached $(basename "$output") has an unexpected checksum; downloading again"
  fi
  say "Downloading $url"
  curl -fL --retry 3 --retry-delay 3 -o "$output.part" "$url" || die "Download failed: $url"
  mv "$output.part" "$output"
  if [ -n "$expected" ]; then
    local actual
    actual=$(sha256_file "$output")
    [ "$actual" = "$expected" ] || die "Checksum mismatch for $(basename "$output"): expected $expected, got $actual"
  fi
}

sha256_file() {
  python3 - "$1" <<'PY'
import hashlib, sys
digest = hashlib.sha256()
with open(sys.argv[1], "rb") as handle:
    for block in iter(lambda: handle.read(1 << 20), b""):
        digest.update(block)
print(digest.hexdigest())
PY
}

write_control() {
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
}

say "Checking host tools"
for tool in python3 curl tar xz unzip zip rsync git; do
  check_command "$tool"
done
python3 -c 'import yaml' >/dev/null 2>&1 || die "Python module PyYAML is required. Install it with: sudo apt-get install python3-yaml"
uname -s | grep -qi linux || die "This template targets Linux (including WSL2). Detected: $(uname -s)"
arch=$(uname -m)
case "$arch" in
  x86_64|aarch64|arm64) ;;
  *) die "Unsupported host architecture: $arch" ;;
esac

[ -n "$THEOS_PATH" ] || die "Theos not found. Install Theos (https://theos.dev/docs/installation) or set THEOS=/path/to/theos."
say "Theos: $THEOS_PATH"
say "Configuration: $APP_NAME ($BUNDLE_ID) $APP_VERSION+$BUILD_NUMBER, iOS $DEPLOYMENT_TARGET+, SDK $SDK_VERSION"

# iOS SDK (from the public theos/sdks releases; never bundled in this repository).
SDK_DIR="$THEOS_PATH/sdks/iPhoneOS$SDK_VERSION.sdk"
if [ ! -d "$SDK_DIR" ]; then
  say "Installing iPhoneOS$SDK_VERSION.sdk into $THEOS_PATH/sdks"
  mkdir -p "$THEOS_PATH/sdks" || die "Cannot create $THEOS_PATH/sdks"
  sdk_archive="$CACHE_ROOT/downloads/iPhoneOS$SDK_VERSION.sdk.tar.xz"
  download "https://github.com/theos/sdks/releases/download/master-146e41f/iPhoneOS$SDK_VERSION.sdk.tar.xz" "$sdk_archive"
  tar -xf "$sdk_archive" -C "$THEOS_PATH/sdks"
  [ -d "$SDK_DIR" ] || die "The SDK archive did not contain iPhoneOS$SDK_VERSION.sdk"
else
  say "iOS SDK: $SDK_DIR"
fi

# Flutter SDK.
if [ -z "$FLUTTER_SDK" ]; then
  say "Flutter SDK not found; installing Flutter $FLUTTER_VERSION"
  flutter_archive="$CACHE_ROOT/downloads/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  download "$FLUTTER_RELEASE_BASE/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" "$flutter_archive" "$FLUTTER_LINUX_SHA256"
  mkdir -p "$HOME/sdk"
  tar -xf "$flutter_archive" -C "$HOME/sdk"
  FLUTTER_SDK="$HOME/sdk/flutter"
fi
export PATH="$FLUTTER_SDK/bin:$PATH"
say "Flutter SDK: $FLUTTER_SDK ($("$FLUTTER_SDK/bin/flutter" --version 2>/dev/null | head -1))"
"$FLUTTER_SDK/bin/flutter" config --no-analytics >/dev/null 2>&1 || true
if [ ! -x "$FLUTTER_SDK/bin/cache/artifacts/engine/linux-x64/impellerc" ]; then
  say "Downloading Linux engine artifacts (impellerc, font-subset)"
  "$FLUTTER_SDK/bin/flutter" precache --linux
fi

# Hikari LLVM 20.x toolchain.
if [ -z "$HIKARI_BIN_DIR" ]; then
  say "Hikari toolchain not found; installing the pinned LLVM 20.1.5 release"
  hikari_archive="$CACHE_ROOT/downloads/Hikari-LLVM-20.1.5b-Linux.tar.xz"
  hikari_expected="$HIKARI_TARBALL_SHA256"
  if [ "${HIKARI_SKIP_SHA:-0}" = "1" ]; then hikari_expected=""; fi
  download "$HIKARI_RELEASE_URL" "$hikari_archive" "$hikari_expected"
  tmp_dir=$(mktemp -d)
  trap 'rm -rf "$tmp_dir"' EXIT
  tar -xf "$hikari_archive" -C "$tmp_dir"
  top=$(find "$tmp_dir" -maxdepth 2 -type f -path '*/bin/clang' | head -1)
  [ -n "$top" ] || die "Unexpected Hikari archive layout"
  hikari_root=$(dirname "$(dirname "$top")")
  destination="$THEOS_PATH/toolchain/hikari-llvm20"
  mkdir -p "$destination" || die "Cannot write to $THEOS_PATH/toolchain. Check Theos permissions."
  cp -a "$hikari_root/." "$destination/"
  HIKARI_BIN_DIR="$destination/bin"
  export PATH="$HIKARI_BIN_DIR:$PATH"
fi
say "Hikari toolchain: $HIKARI_BIN_DIR"
"$HIKARI_BIN_DIR/clang" --version | head -1

# The Hikari lld build expects libxml2.so.16 (Arch/Manjaro soname). On distros
# that ship libxml2.so.2 only, provide a private compatibility symlink.
HIKARI_ROOT=$(CDPATH= cd -- "$HIKARI_BIN_DIR/.." && pwd)
COMPAT_DIR="$HIKARI_ROOT/lib/host-compat"
mkdir -p "$COMPAT_DIR"
if ! LD_LIBRARY_PATH="$COMPAT_DIR" "$HIKARI_BIN_DIR/ld64.lld" --version >/dev/null 2>&1; then
  libxml2=$(ldconfig -p 2>/dev/null | awk '/libxml2\.so\.2 \(/{print $NF; exit}')
  [ -n "$libxml2" ] || die "Hikari ld64.lld needs libxml2.so.16 and no system libxml2.so.2 was found."
  ln -sf "$libxml2" "$COMPAT_DIR/libxml2.so.16"
  LD_LIBRARY_PATH="$COMPAT_DIR" "$HIKARI_BIN_DIR/ld64.lld" --version >/dev/null 2>&1 \
    || die "Hikari ld64.lld cannot run even with the libxml2 compatibility link."
  say "Configured lld compatibility link: $COMPAT_DIR/libxml2.so.16 -> $libxml2"
fi
LD_LIBRARY_PATH="$COMPAT_DIR" "$HIKARI_BIN_DIR/ld64.lld" --version | head -1

# Linux-hosted AOT compiler for Flutter iOS release/profile snapshots.
GEN_SNAPSHOT="$CACHE_ROOT/gen_snapshot/$GEN_SNAPSHOT_VERSION/gen_snapshot"
if [ ! -x "$GEN_SNAPSHOT" ]; then
  zip_path="$CACHE_ROOT/downloads/gen_snapshot-release-linux-x64-$GEN_SNAPSHOT_VERSION.zip"
  download "https://github.com/arxdeus/xcross_gen_snapshot/releases/download/$GEN_SNAPSHOT_VERSION/gen_snapshot-release-linux-x64.zip" \
    "$zip_path" "$GEN_SNAPSHOT_LINUX_X64_SHA256"
  mkdir -p "$(dirname "$GEN_SNAPSHOT")"
  unzip -q -o "$zip_path" gen_snapshot -d "$(dirname "$GEN_SNAPSHOT")"
  chmod +x "$GEN_SNAPSHOT"
fi
say "AOT compiler: $GEN_SNAPSHOT"

# Flutter iOS engine artifacts matching the SDK engine revision.
ENGINE_DIR="$CACHE_ROOT/flutter-engine/$FLUTTER_ENGINE_HASH/ios-release"
if [ ! -f "$ENGINE_DIR/Flutter.xcframework/ios-arm64/Flutter.framework/Flutter" ]; then
  zip_path="$CACHE_ROOT/downloads/ios-release-$FLUTTER_ENGINE_HASH.zip"
  download "$FLUTTER_RELEASE_BASE/flutter/$FLUTTER_ENGINE_HASH/ios-release/artifacts.zip" "$zip_path" "5abf16a0a11c722414637b7e0bf448c4bb81cbe648f041786b99a4eec9ce1bed"
  mkdir -p "$ENGINE_DIR"
  unzip -q -o "$zip_path" -d "$ENGINE_DIR"
fi
say "Flutter iOS engine: $ENGINE_DIR"

write_control
say "Rendering Info.plist"
python3 - "$PROJECT_ROOT" <<'PY'
import os, sys
from pathlib import Path
root = Path(sys.argv[1])
template = (root / "platform/ios/Resources/Info.plist.in").read_text(encoding="utf-8")
for key, name in {
    "@APP_NAME@": "APP_NAME", "@DISPLAY_NAME@": "DISPLAY_NAME", "@BUNDLE_ID@": "BUNDLE_ID",
    "@APP_VERSION@": "APP_VERSION", "@BUILD_NUMBER@": "BUILD_NUMBER", "@DEPLOYMENT_TARGET@": "DEPLOYMENT_TARGET",
}.items():
    template = template.replace(key, os.environ[name])
out = root / "build" / "generated"
out.mkdir(parents=True, exist_ok=True)
(out / "Info.plist").write_text(template, encoding="utf-8")
PY

say "Setup complete. Run 'make doctor' to verify, then 'make package' to build the IPA."
