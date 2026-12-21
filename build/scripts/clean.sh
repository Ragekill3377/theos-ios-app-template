#!/bin/bash
# Removes build outputs but keeps downloaded tool caches outside the project.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/paths.sh"
cd "$PROJECT_ROOT"
say "Cleaning project build outputs"
rm -rf .theos packages build/flutter build/out build/host build/generated
rm -rf app/.dart_tool app/build
rm -f compile_commands.json
say "Clean complete (downloaded tool caches in $CACHE_ROOT were kept)"
