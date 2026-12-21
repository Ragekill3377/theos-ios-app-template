#!/bin/bash
# Shared helpers for template build scripts. Source this file, do not execute it.

set -euo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
PROJECT_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)
export PROJECT_ROOT

# Load config/app.mk into the environment when variables are not already exported by make.
load_config() {
  local key value
  while IFS='=' read -r key value; do
    key=$(printf '%s' "$key" | tr -d '[:space:]')
    [ -n "$key" ] || continue
    case "$key" in \#*) continue ;; esac
    value=$(printf '%s' "$value" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    if [ -z "${!key:-}" ]; then
      export "$key=$value"
    fi
  done < "$PROJECT_ROOT/config/app.mk"
}

load_config

CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}/theos-ios-template"
export CACHE_ROOT

THEOS_PATH=$(sh "$SCRIPT_DIR/find_theos.sh" || true)
FLUTTER_SDK=$(sh "$SCRIPT_DIR/find_flutter.sh" || true)
HIKARI_BIN_DIR=$(sh "$SCRIPT_DIR/find_hikari.sh" "$THEOS_PATH" || true)
export THEOS_PATH FLUTTER_SDK HIKARI_BIN_DIR
if [ -n "$HIKARI_BIN_DIR" ]; then
  export PATH="$HIKARI_BIN_DIR:$PATH"
  export LD_LIBRARY_PATH="$HIKARI_BIN_DIR/../lib/host-compat:${LD_LIBRARY_PATH:-}"
fi

# Versions pinned for reproducible Linux builds.
FLUTTER_VERSION="3.50.3"
FLUTTER_ENGINE_HASH="95122026668d749d712dbdb069255e7385e5029f"
FLUTTER_LINUX_SHA256="2e33e549e2dc61593bad95296ca55da2bae072c2d84e9c010d80a982037364ce"
FLUTTER_RELEASE_BASE="https://storage.googleapis.com/flutter_infra_release"
HIKARI_RELEASE_URL="https://github.com/Ragekill3377/Hikari-Linux-Builds/releases/download/v3.0-llvm20.1.5-linux-full-release/Hikari-LLVM-20.1.5b-Aethereux-Full-Release-Linux.tar.xz"
# The upstream release does not publish a checksum file; this is the SHA-256 of the
# archive recorded when the template was built. Set HIKARI_SKIP_SHA=1 to bypass.
HIKARI_TARBALL_SHA256="5341e1b49f21f494ef9e8dbe91db31d3c0135c8ab2d7bd7a520a4d6a92ceb063"
GEN_SNAPSHOT_VERSION="3.50.3"
GEN_SNAPSHOT_LINUX_X64_SHA256="0631ad376865bfcea6c801d7bde89d50e335c435e992798ac2736fb0ee32aa14"
export FLUTTER_VERSION FLUTTER_ENGINE_HASH FLUTTER_LINUX_SHA256 FLUTTER_RELEASE_BASE
export HIKARI_RELEASE_URL HIKARI_TARBALL_SHA256 GEN_SNAPSHOT_VERSION GEN_SNAPSHOT_LINUX_X64_SHA256

say() { printf '==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }
