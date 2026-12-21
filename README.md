# Theos Flutter iOS App Template

A general-purpose Flutter + native iOS application template. It builds a real ARM64 iOS `.ipa` on Linux or WSL2 with [Theos](https://theos.dev), using the Hikari LLVM 20 toolchain, an iOS SDK, and a Linux-hosted Flutter AOT pipeline. No macOS machine and no Xcode are needed.

The template combines:

- **Flutter / Dart** for UI, state, navigation and services.
- **C** for portable utilities (CRC-32, Base64).
- **C++20** for a strict JSON parser/formatter and UTF-8 text utilities.
- **Objective-C** for the UIKit app entry point and `AppDelegate`.
- **Objective-C++** for UIKit/Foundation platform services exposed to Dart.

It contains no Swift code.

## Features

- Builds a release ARM64 iOS application and packages `Payload/AppTemplate.app` into an IPA with Theos (`PACKAGE_FORMAT = ipa`).
- Flutter AOT pipeline runs fully on Linux: kernel compilation, `gen_snapshot` Mach-O dylib output, asset bundling, Material font and Metal shaders.
- One stable C ABI (`native/include/at_native.h`) reached from Dart through `dart:ffi` (`DynamicLibrary.process()` on iOS).
- Working demo screens: Home, JSON Studio, Text Lab, Encoding & CRC, Device & Clipboard, Local Files, Network Check, Settings, Diagnostics and About.
- Riverpod state management, GoRouter navigation, Material 3 theme, JSON-file settings storage.
- Host-native unit tests plus Dart/FFI and widget tests.
- A setup, doctor and IPA validation workflow.

## Requirements

- Linux x86_64 or WSL2 with Ubuntu 22.04/24.04 (native Linux is faster; on WSL keep the project in the Linux file system, e.g. `~/theos-ios-app-template`, not on `/mnt/c` or `/mnt/d`).
- Theos installed (e.g. `~/theos`) with its Linux toolchain and `ldid`.
- Common tools: `git`, `python3`, `python3-yaml` (PyYAML), `curl`, `tar`, `xz`, `unzip`, `zip`, `rsync`, and a host C/C++ compiler (`clang`/`clang++` or `gcc`/`g++`) for host tests.
- Network access for the first setup run (downloads are cached in `~/.cache/theos-ios-template`).

`make setup` installs or verifies everything else:

| Component | Pinned version |
| --- | --- |
| Flutter SDK | 3.50.3 stable (Dart 3.14.3, engine `95122026668d749d712dbdb069255e7385e5029f`) |
| Hikari LLVM | LLVM 20.1.5b (`v3.0-llvm20.1.5-linux-full-release`) |
| iOS SDK | iPhoneOS 16.5 (`theos/sdks` `master-146e41f`) |
| Deployment target | iOS 15.0 |
| Linux `gen_snapshot` | 3.50.3 (prebuilt from `xcross_gen_snapshot`) |
| Flutter iOS engine artifacts | `ios-release` for the pinned engine hash |

## Quick start

```bash
git clone https://github.com/Ragekill3377/theos-ios-app-template.git
cd theos-ios-app-template

# Optional: point to your Theos install if it is not in ~/theos
export THEOS=~/theos

make setup      # downloads/verifies SDK, Flutter, Hikari, engine artifacts, gen_snapshot
make doctor     # verifies host tools, toolchain, SDK, framework and config
make package    # builds Flutter + native code, links, stages, packages and validates the IPA
```

On WSL2, run these commands inside the Linux home directory. Copy or clone the repository there first; running Flutter from `/mnt/c` or `/mnt/d` fails when it sets file times.

### Output

The IPA is copied to:

```text
build/out/AppTemplate-1.0.0-1-unsigned.ipa
```

Theos also writes `packages/com.example.apptemplate_1.0.0.ipa`. `make package` validates the copied IPA and prints `IPA_PATH=...`.

### Signing

The produced IPA is **unsigned**. The app executable is ad-hoc signed with Theos `ldid`; `Info.plist` and the IPA archive are not protected by an App Store or development provisioning signature. To install on a physical device, sign the IPA with your own certificate and provisioning profile (for example with `ldid`, `codesign` on macOS, or a sideloading tool). See [ Limitations ](#limitations).

## Commands

| Command | Action |
| --- | --- |
| `make setup` | Install or verify SDK, Flutter SDK, Hikari toolchain, `gen_snapshot`, iOS engine artifacts; render `Info.plist`; sync `control`. |
| `make doctor` | Diagnose the host, toolchain, SDK, Flutter, engine and config. Runs a C/C++20/ObjC/ObjC++ compile/link smoke test. |
| `make package` | Run the Flutter AOT build, compile/link with Theos, stage frameworks and metadata, create the IPA, copy to `build/out` and validate it. |
| `make rebuild` | `make clean` followed by `make package`. |
| `make test` | Build the host native library, run native C/C++ tests, then run all Dart, FFI and widget tests. |
| `make verify` | Validate the newest IPA in `build/out`. |
| `make clean` | Remove project build outputs, `.theos`, `packages` and Flutter build folders. Downloaded caches in `~/.cache/theos-ios-template` are kept. |
| `make stage` | Theos target: compile and stage `AppTemplate.app` without packaging. |

Environment variables understood by the scripts: `THEOS` (Theos path), `FLUTTER_ROOT` (Flutter SDK path), `HIKARI_BIN` (Hikari `bin` directory), `CACHE_ROOT` (download/AOT cache), `HOST_CC`/`HOST_CXX` (host test compiler).

## Project structure

```text
.
├── Makefile                      # Theos entry point; starts with PACKAGE_FORMAT = ipa, ARCHS = arm64
├── control                       # Theos package metadata (kept in sync with config/app.mk)
├── config/
│   └── app.mk                    # App name, display name, bundle ID, version, deployment target, SDK
├── platform/ios/
│   ├── Resources/Info.plist.in   # App bundle Info.plist template
│   ├── Resources/AppFrameworkInfo.plist
│   └── Sources/                  # main.m, AppDelegate.h/.m (Objective-C, ARC)
├── native/
│   ├── include/at_native.h       # Stable C ABI for Dart FFI and platform code
│   └── src/
│       ├── at_c.c                # C: CRC-32, Base64, ABI/build identity
│       ├── at_json.cpp           # C++20: strict JSON validator, formatter, minifier
│       ├── at_text.cpp           # C++20: UTF-8 stats, upper/lower/reverse
│       └── at_platform.mm        # Objective-C++: UIDevice, NSBundle, NSLocale, UIPasteboard
├── app/                          # Flutter application
│   ├── pubspec.yaml
│   ├── lib/
│   │   ├── main.dart
│   │   ├── app/                  # App shell, settings provider
│   │   ├── navigation/           # GoRouter routes
│   │   ├── core/                 # AppInfo, validators, formatters
│   │   ├── theme/                # Design tokens, Material 3 theme
│   │   ├── widgets/              # AppPage, SectionCard, InfoRow
│   │   ├── services/             # Native FFI, preferences, files, HTTP, clipboard, logger
│   │   └── features/             # Home, tools, settings, diagnostics, about
│   ├── assets/data/              # Sample JSON and text assets
│   └── test/                     # FFI, validator, formatter and widget tests
├── tests/native/native_tests.cpp # Host-side C/C++ tests
├── build/scripts/
│   ├── paths.sh                  # Shared paths, pinned versions, hashes, helpers
│   ├── setup.sh                  # Dependency installer/verifier
│   ├── doctor.sh                 # Diagnostics and smoke test
│   ├── flutter_build.py          # Linux-hosted Flutter iOS AOT build
│   ├── prepare_build.sh          # Theos before-all hook
│   ├── stage_app.sh              # Theos after-stage hook (frameworks, plist, PkgInfo)
│   ├── collect_package.sh        # Theos after-package hook (copy + validate)
│   ├── validate_ipa.py           # IPA structure and Mach-O validation
│   ├── run_tests.sh              # Host tests
│   ├── clean.sh
│   └── find_theos.sh / find_flutter.sh / find_hikari.sh
└── docs/                         # Architecture, build pipeline, FFI, configuration, troubleshooting
```

## How the build works

1. `make package` starts Theos with `TARGET=iphone:clang:16.5:15.0`, `SDKBINPATH` and compilers set to Hikari LLVM 20, and `ARCHS = arm64`.
2. `before-AppTemplate-all` runs `build/scripts/prepare_build.sh`, which runs `build/scripts/flutter_build.py`:
   - `flutter pub get`
   - `frontend_server` AOT kernel compilation (`--target=flutter --aot --tfa --target-os ios`) into `build/flutter/app.dill`
   - asset bundling, MaterialIcons font, compiled Metal shaders, `AssetManifest.bin`, `FontManifest.json`
   - Linux `gen_snapshot` (`--snapshot_kind=app-aot-macho-dylib`) produces `App.framework/App`, an ARM64 Mach-O dylib
   - generates `Info.plist`, `PkgInfo`, `App.framework/Info.plist`, and copies `Flutter.framework` from the cached engine
3. Theos compiles `main.m`, `AppDelegate.m`, `at_c.c`, `at_json.cpp`, `at_text.cpp` and `at_platform.mm` with Hikari clang/clang++ (C++20, ARC for Objective-C), and links the `AppTemplate` Mach-O executable against `Flutter.framework` with `ld64.lld` (`-fuse-ld=lld`) and rpath `@executable_path/Frameworks`.
4. Theos stages `Applications/AppTemplate.app`; `after-AppTemplate-stage` injects `Flutter.framework`, `App.framework`, `flutter_assets`, `Info.plist` and `PkgInfo`.
5. Theos `ipa.mk` zips `Payload/AppTemplate.app` into `packages/com.example.apptemplate_1.0.0.ipa`.
6. `after-package` copies it to `build/out/AppTemplate-1.0.0-1-unsigned.ipa` and runs `validate_ipa.py`.

More detail: [docs/build-pipeline.md](docs/build-pipeline.md).

## Tests

```bash
make test
```

This command:

- Builds `build/host/libatnative.so` from `native/src` with the host compiler.
- Compiles and runs `tests/native/native_tests.cpp` (ABI identity, CRC-32, Base64, JSON, UTF-8 text stats/transforms, error paths).
- Runs `flutter test` in `app/` with `AT_NATIVE_LIB` set through `--dart-define` and the environment, covering native FFI, validators, formatters and widget navigation/settings tests.

`flutter analyze` in `app/` is also clean. UI screens were not exercised on a physical iOS device in this environment.

## Configuration

Edit `config/app.mk` to change `APP_NAME`, `DISPLAY_NAME`, `BUNDLE_ID`, `APP_VERSION`, `BUILD_NUMBER`, `DEPLOYMENT_TARGET`, `SDK_VERSION` or `ENTITLEMENTS_PLIST`. `make setup` regenerates `control` and `build/generated/Info.plist`; every `make package` also syncs `control` and renders `Info.plist` from the template. Keep `app/pubspec.yaml`'s `version` aligned with `APP_VERSION+BUILD_NUMBER` (the build warns when they differ).

See [docs/configuration.md](docs/configuration.md).

## Adding native code

Add a function to `native/include/at_native.h`, implement it in C (`at_c.c`), C++20 (`at_json.cpp`/`at_text.cpp`) or Objective-C++ (`at_platform.mm`), add the source file to `AppTemplate_FILES` in the root `Makefile`, declare a Dart binding in `app/lib/services/native/native_core.dart`, and extend the host native tests and Dart FFI tests. See [docs/native-ffi.md](docs/native-ffi.md).

## Limitations

- The IPA is unsigned (ad-hoc signed executable only). There is no App Store or development provisioning signature and no entitlements by default.
- No Flutter plugins are integrated. iOS plugins usually ship Swift or CocoaPods binaries; this template intentionally avoids Swift and uses a direct C ABI instead. Adding Swift or plugin pods would require a different build flow.
- No Flutter DevTools / hot reload on device: the pipeline builds release AOT snapshots only. Debug/profile modes are not wired into `make package`.
- Simulator builds (x86_64/arm64 simulator slices) are not produced; only device ARM64.
- iPad multitasking, app icons, custom launch storyboards and asset catalogs are not included.
- Flutter Linux host engine artifacts are downloaded by `make setup` to compile shaders and bundled assets on Linux.
- `Hikari-Linux-Builds` does not publish an explicit license for the toolchain archive; review the upstream Hikari project before redistribution. `xcross_gen_snapshot` is a separate prebuilt `gen_snapshot` used for the Dart AOT step; its repository is credited below.
- The build was developed and verified on Ubuntu 24.04 under WSL2. Native Linux should work the same when dependencies are installed.

## Credits and licenses

- Template code: MIT License (see `LICENSE`).
- [Flutter](https://flutter.dev): BSD-3-Clause.
- [Theos](https://theos.dev): GPL-3.0 (used as a separate build tool; not vendored here).
- [Hikari LLVM](https://github.com/Aethereux/Hikari-LLVM19) Linux build (`Ragekill3377/Hikari-Linux-Builds`, release `v3.0-llvm20.1.5-linux-full-release`): LLVM 20.1.5, no explicit license file in the release archive.
- [xcross_gen_snapshot](https://github.com/arxdeus/xcross_gen_snapshot): source of the prebuilt Linux `gen_snapshot` (release 3.50.3). Downloaded at setup time, not vendored.
- [theos/sdks](https://github.com/theos/sdks): iOS SDK tarballs (Apple SDK terms apply).
- [material_ui](https://pub.dev/packages/material_ui), [ffi](https://pub.dev/packages/ffi), [flutter_riverpod](https://pub.dev/packages/flutter_riverpod), [go_router](https://pub.dev/packages/go_router): pub.dev packages with their own licenses.

## Documentation

- [Architecture](docs/architecture.md)
- [Build pipeline](docs/build-pipeline.md)
- [Native FFI and adding modules](docs/native-ffi.md)
- [Configuration](docs/configuration.md)
- [Troubleshooting](docs/troubleshooting.md)
