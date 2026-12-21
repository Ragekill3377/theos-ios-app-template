# Configuration

## `config/app.mk`

This is the single source of truth for app identity and build settings:

```make
APP_NAME = AppTemplate
DISPLAY_NAME = App Template
BUNDLE_ID = com.example.apptemplate
APP_VERSION = 1.0.0
BUILD_NUMBER = 1
DEPLOYMENT_TARGET = 15.0
SDK_VERSION = 16.5
ENTITLEMENTS_PLIST =
```

| Variable | Used by |
| --- | --- |
| `APP_NAME` | Theos target/bundle name, executable name, generated paths, IPA name prefix. |
| `DISPLAY_NAME` | `CFBundleDisplayName` in `Info.plist`, `control` Name, Dart `AppInfo.displayName`. |
| `BUNDLE_ID` | `CFBundleIdentifier`, `control` Package, Dart `AppInfo.bundleId`, IPA validation. |
| `APP_VERSION` | `CFBundleShortVersionString`, `control` Version, Dart `AppInfo.version`, IPA file name. |
| `BUILD_NUMBER` | `CFBundleVersion`, Dart `AppInfo.buildNumber`, IPA file name. |
| `DEPLOYMENT_TARGET` | Theos `TARGET`, `MinimumOSVersion`, `gen_snapshot --macho-min-os-version`, App.framework Info.plist, Dart `AppInfo.deploymentTarget`. |
| `SDK_VERSION` | Theos `TARGET` and expected SDK directory `$THEOS/sdks/iPhoneOS<version>.sdk`. |
| `ENTITLEMENTS_PLIST` | Optional path to an entitlements plist for ldid ad-hoc signing. Empty means none. |

After changing values:

1. Update `app/pubspec.yaml` `version:` to `<APP_VERSION>+<BUILD_NUMBER>` (a warning is printed when they differ; `config/app.mk` wins for the bundle).
2. Run `make setup` (or `make package`) to regenerate `control` and `build/generated/Info.plist`.
3. Optionally set `THEOS_PACKAGE_BASE_VERSION` or use Theos's standard overrides if you need different package versioning; the root `control` remains authoritative for this template.

`app/lib/core/app_info.dart` reads the values from compile-time defines (`AT_APP_NAME`, `AT_DISPLAY_NAME`, `AT_BUNDLE_ID`, `AT_VERSION`, `AT_BUILD_NUMBER`, `AT_DEPLOYMENT_TARGET`, `AT_FLUTTER_VERSION`, `AT_BUILD_MODE`) that `flutter_build.py` passes to the kernel compiler. Defaults exist for `flutter test` and standalone analysis.

## Environment variables

| Variable | Meaning |
| --- | --- |
| `THEOS` | Theos root. Default search: `$THEOS`, `~/theos`, `/opt/theos`, `/usr/local/theos`, `/usr/share/theos`. |
| `FLUTTER_ROOT` | Flutter SDK root. Default search: `$FLUTTER_ROOT`, `~/sdk/flutter`, `~/flutter`, `/opt/flutter`, `/usr/local/flutter`, `flutter` on `PATH`. |
| `HIKARI_BIN` / `HIKARI_PATH` | Hikari `bin` directory. Default search: Theos toolchain directory (`hikari*`, `Hikari*`), `~/.local/opt`, `~/tools`, `~/sdk`. |
| `CACHE_ROOT` | Download and engine cache. Default `~/.cache/theos-ios-template` (or `$XDG_CACHE_HOME`). |
| `HOST_CC`, `HOST_CXX` | Compilers used by `make test` for the Linux native test library. Default `/usr/bin/clang` and `/usr/bin/clang++`. |
| `HIKARI_SKIP_SHA` | Mentioned in `paths.sh` comments; set to `1` to skip checksum verification only if the upstream archive changes. The default pinned hash is `5341e1b4...`. |

`build/scripts/paths.sh` also pins Flutter `3.50.3`, the engine hash, the Linux Flutter tarball SHA-256, the Hikari archive URL/SHA-256, `gen_snapshot` version/SHA-256, and the iOS engine artifacts SHA-256.

## Signing and entitlements

The pipeline produces an unsigned IPA:

- Theos runs `ldid` for ad-hoc signing of the executable (`TARGET_CODESIGN = $(THEOS)/toolchain/linux/iphone/bin/ldid`).
- `Info.plist` and the IPA are not signed for distribution.
- If `ENTITLEMENTS_PLIST` is set, the Makefile exports it; add Theos's `$(APP_NAME)_ENTITLEMENTS` if you need ldid to embed those entitlements.
- For a device install, sign the IPA with your own certificate/provisioning profile after `make package`. Never commit certificates, profiles or keys; `.gitignore` excludes `*.p12`, `*.mobileprovision`, `*.cer`, `*.key` and `*.ipa`.

## Flutter dependencies

`app/pubspec.yaml` depends on:

- `flutter` (SDK) and `material_ui` (Material widgets in Flutter 3.50+; UI imports `package:material_ui/material_ui.dart`);
- `ffi` for native memory and library loading;
- `flutter_riverpod` for state;
- `go_router` for navigation;
- dev: `flutter_test` and `flutter_lints`.

`pubspec.lock` is committed for reproducible resolution. There are no plugin packages and no iOS pod dependencies.

## Changing the iOS SDK or Flutter version

1. Update `SDK_VERSION` in `config/app.mk` and make sure `$THEOS/sdks/iPhoneOS<SDK_VERSION>.sdk` exists (or adjust the URL in `setup.sh`).
2. For a new Flutter version, update `FLUTTER_VERSION`, `FLUTTER_ENGINE_HASH`, `FLUTTER_LINUX_SHA256` in `build/scripts/paths.sh`; update `GEN_SNAPSHOT_VERSION` and `GEN_SNAPSHOT_LINUX_X64_SHA256` when a matching `xcross_gen_snapshot` release exists; update the iOS engine artifacts SHA-256 in `setup.sh`. `flutter_build.py` reads the same environment variables.
3. Remove the old cache under `~/.cache/theos-ios-template` if the engine hash changed and run `make setup`, `make doctor` and `make package`.

## Build outputs

| Path | Content |
| --- | --- |
| `build/flutter/` | Flutter AOT outputs (`app.dill`, `App.framework`, `Frameworks/`, generated `Info.plist`, `PkgInfo`). |
| `build/host/` | Host test library and native test binary. |
| `build/generated/` | Info.plist rendered by `make setup`. |
| `.theos/` | Theos objects and staging directory. |
| `packages/` | Theos IPA (`com.example.apptemplate_1.0.0.ipa`). |
| `build/out/` | Final copied and validated IPA (`AppTemplate-1.0.0-1-unsigned.ipa`). |

All of these are ignored by git. `make clean` removes them; the cache in `~/.cache/theos-ios-template` is kept.
