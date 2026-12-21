# Troubleshooting

Run `make doctor` first. It reports missing tools, toolchain problems, SDK issues, cache mismatches and configuration errors, and it runs a small compile/link smoke test for C, C++20, Objective-C and Objective-C++.

## `Failed to set file modification time ... Operation not permitted` or exit code 66

Flutter cannot write `.dart_tool/package_config.json` correctly on DrvFs (`/mnt/c`, `/mnt/d`) in WSL. Clone or copy the project into the Linux file system, for example:

```bash
rsync -a --exclude .git --exclude app/.dart_tool --exclude build \
  /mnt/d/flutter-dart-ios-app-base/ ~/theos-ios-app-template/
cd ~/theos-ios-app-template
```

Run all builds and tests from the Linux path. If you edit files on Windows, sync them to the Linux copy before building.

## `Theos was not found`

Install Theos (https://theos.dev/docs/installation) or set `THEOS`:

```bash
export THEOS=~/theos
make doctor
```

`make setup` installs the iOS SDK into `$THEOS/sdks` if it is missing.

## `Theos does not support PACKAGE_FORMAT=ipa`

Update Theos to a recent revision. The root `Makefile` must keep `PACKAGE_FORMAT = ipa` as its first line and include `$(THEOS_MAKE_PATH)/application.mk` and Theos `ipa.mk` packaging support.

## `Hikari llvm toolchain not found`

`make setup` downloads the pinned Hikari archive and installs it to `$THEOS/toolchain/hikari-llvm20`. If the toolchain is elsewhere, set `HIKARI_BIN=/path/to/hikari/bin`. `make doctor` checks that `clang`, `clang++` and `ld64.lld` exist and that the version is LLVM 20.x.

## `ld64.lld: error while loading shared libraries: libxml2.so.16`

Hikari links `ld64.lld` against `libxml2.so.16`, while Ubuntu ships `libxml2.so.2`. `make setup` creates `lib/host-compat/libxml2.so.16` inside the Hikari directory and the scripts add it to `LD_LIBRARY_PATH`. If you installed Hikari manually, run `make setup` or create the link yourself:

```bash
ln -sf /usr/lib/x86_64-linux-gnu/libxml2.so.2 \
  "$HIKARI_ROOT/lib/host-compat/libxml2.so.16"
```

## `ld64.lld: error: must specify -platform_version` / `missing or unsupported -arch arm64`

Do not pass `--ld-path=.../ld64.lld`. Use `-fuse-ld=lld` with Hikari's `bin` directory on `PATH`. In that mode clang adds `-arch arm64` and `-platform_version ios ...`. The template's `Makefile` already does this.

## `undefined symbol: __gxx_personality_v0` when loading `libatnative.so`

The host test shared library was linked with the C driver instead of the C++ driver. `build/scripts/run_tests.sh` links it with `/usr/bin/clang++` (or `HOST_CXX`) so the C++ runtime is included.

## Host tests use the wrong compiler

`build/scripts/paths.sh` puts Hikari first on `PATH`, and Hikari clang is an iOS cross-compiler. `run_tests.sh` therefore invokes `/usr/bin/clang` and `/usr/bin/clang++` explicitly. Override with `HOST_CC` and `HOST_CXX` if needed. If `/usr/bin/clang` is absent, install clang or set `HOST_CC`/`HOST_CXX` to gcc/g++ (the sources compile with GCC as well).

## `gen_snapshot does not run` or wrong Flutter engine

The cached `gen_snapshot` and `Flutter.framework` must match the Flutter SDK version and engine hash pinned in `build/scripts/paths.sh`. To reset:

```bash
rm -rf ~/.cache/theos-ios-template
make setup
make doctor
```

`flutter_build.py` verifies the `FlutterEngine` key in the cached `Flutter.framework/Info.plist` against the SDK's engine hash before compiling.

## `impellerc not found`

`make setup` runs `flutter precache --linux` when the Linux engine artifacts are missing. If you installed Flutter manually, run:

```bash
"$FLUTTER_ROOT/bin/flutter" precache --linux
```

## `python3 -c 'import yaml'` fails

Install PyYAML:

```bash
sudo apt-get install python3-yaml
```

## Staged bundle is missing frameworks or `Info.plist`

`after-AppTemplate-stage` copies these files from `build/flutter`. If the Flutter build failed or was skipped, run `make clean && make package`. `stage_app.sh` checks for `App.framework`, `flutter_assets/AssetManifest.bin`, `FontManifest.json`, `App.framework/Info.plist` and the staged executable, and stops with a clear message when something is missing.

## IPA validation fails

`make package` validates the IPA and stops on errors. Run `make verify` to validate the newest IPA in `build/out`. Common causes:

- Old `build/flutter` outputs from another config: run `make clean && make package`.
- `APP_NAME` changed but stale files in `.theos` or `build/flutter`: clean and rebuild.
- `Info.plist` values out of sync with `config/app.mk`: `make setup` then `make package`.
- `pubspec.yaml` version differs from `config/app.mk`: update `version:` to `<APP_VERSION>+<BUILD_NUMBER>`.

## App installs but does not launch on a device

- The IPA is unsigned for distribution. Sign it with a development certificate and provisioning profile, or install with an ad-hoc method that matches your device.
- Check that the deployment target (iOS 15.0) is supported by the device.
- Flutter's `DynamicLibrary.process()` requires the native symbols to be linked into the app executable. If you add native source files, make sure they are listed in `AppTemplate_FILES` and actually linked (the executable must reference them; unused object files can be dropped). `validate_ipa.py` confirms the executable links `Flutter.framework`; `strings`/`llvm-nm` on the staged executable can confirm `at_*` symbols.

## Flutter analyzer reports `package:flutter/material.dart is deprecated`

Flutter 3.50 deprecated that import. Use `package:material_ui/material_ui.dart`; the template already depends on `material_ui`.

## UI tests hang in `pumpAndSettle` or on file I/O

`testWidgets` runs inside a fake-async zone. Real file I/O (`Directory.systemTemp.createTemp`, `File.exists`, etc.) will not complete unless it is wrapped in `tester.runAsync(...)`. `app/test/widget_test.dart` uses `tester.runAsync` for preferences setup, and each app instance creates its own `GoRouter` so tests do not share navigation state.

## Hikari prints random-seed and "Initializing Hikari Core" lines

These messages are printed by the Hikari compiler on every invocation. They do not indicate an error.
