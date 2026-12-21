#!/bin/bash
# Copies the IPA produced by Theos to build/out with a clear name and validates it.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/paths.sh"

shopt -s nullglob
candidates=("$PROJECT_ROOT"/packages/*.ipa)
[ "${#candidates[@]}" -gt 0 ] || die "Theos did not produce an IPA in packages/. Check the make output above."
newest=$(ls -1t "${candidates[@]}" | head -1)

out_dir="$PROJECT_ROOT/build/out"
mkdir -p "$out_dir"
out_file="$out_dir/${APP_NAME}-${APP_VERSION}-${BUILD_NUMBER}-unsigned.ipa"
cp -f "$newest" "$out_file"
say "IPA copied to build/out/$(basename "$out_file")"

python3 "$PROJECT_ROOT/build/scripts/validate_ipa.py" "$out_file"
echo "IPA_PATH=$out_file"
