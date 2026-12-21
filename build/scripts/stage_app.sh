#!/bin/bash
# Copies Flutter frameworks, assets and generated metadata into the Theos staging bundle.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/paths.sh"

APP_BUNDLE="${1:-}"
[ -n "$APP_BUNDLE" ] || die "Usage: stage_app.sh <staged .app path>"
[ -d "$APP_BUNDLE" ] || die "Staged app bundle not found: $APP_BUNDLE"

FLUTTER_OUT="$PROJECT_ROOT/build/flutter"
[ -f "$FLUTTER_OUT/App.framework/App" ] || die "Flutter outputs missing. Run: make package"
[ -f "$FLUTTER_OUT/Info.plist" ] || die "Generated Info.plist missing. Run: make package"

say "Staging Flutter outputs into $(basename "$APP_BUNDLE")"
rm -rf "$APP_BUNDLE/Frameworks"
mkdir -p "$APP_BUNDLE/Frameworks"

cp -a "$FLUTTER_OUT/Frameworks/Flutter.framework" "$APP_BUNDLE/Frameworks/Flutter.framework"
cp -a "$FLUTTER_OUT/Frameworks/App.framework" "$APP_BUNDLE/Frameworks/App.framework"
cp "$FLUTTER_OUT/Info.plist" "$APP_BUNDLE/Info.plist"
cp "$FLUTTER_OUT/PkgInfo" "$APP_BUNDLE/PkgInfo"

chmod +x "$APP_BUNDLE/$APP_NAME" "$APP_BUNDLE/Frameworks/Flutter.framework/Flutter" "$APP_BUNDLE/Frameworks/App.framework/App"

# Basic bundle assertions before Theos zips the IPA.
[ -x "$APP_BUNDLE/$APP_NAME" ] || die "Staged executable missing: $APP_BUNDLE/$APP_NAME"
[ -d "$APP_BUNDLE/Frameworks/Flutter.framework" ] || die "Flutter.framework missing"
[ -f "$APP_BUNDLE/Frameworks/App.framework/flutter_assets/AssetManifest.bin" ] || die "AssetManifest.bin missing"
[ -f "$APP_BUNDLE/Frameworks/App.framework/flutter_assets/FontManifest.json" ] || die "FontManifest.json missing"
[ -f "$APP_BUNDLE/Frameworks/App.framework/Info.plist" ] || die "App.framework Info.plist missing"

say "Bundle ready: $(du -sh "$APP_BUNDLE" | cut -f1)"
