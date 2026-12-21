# Build pipeline

The goal is a real ARM64 iOS application built on Linux without Xcode. Theos handles native compilation, staging and IPA packaging. A small Python pipeline replaces the Xcode-driven parts of `flutter build ios`.

## Toolchain and pinned versions

| Item | Value |
| --- | --- |
| Host | Linux x86_64 (verified on Ubuntu 24.04 in WSL2) |
| Theos | `/home/rage/theos` (revision `1e1ddfb`) |
| iOS SDK | `iPhoneOS16.5.sdk` from `theos/sdks` release `master-146e41f` |
| Hikari LLVM | `v3.0-llvm20.1.5-linux-full-release`, asset `Hikari-LLVM-20.1.5b-Aethereux-Full-Release-Linux.tar.xz` |
| Hikari clang | `clang version 20.1.5`, revision `dfb9a48616df758fae88acf7fc426b9b208ba30d`, installed at `$THEOS/toolchain/hikari-llvm20` |
| Flutter SDK | 3.50.3 stable (`95122026668d749d712dbdb069255e7385e5029f`) at `~/sdk/flutter` |
| Dart | 3.14.3 |
| AOT compiler | `gen_snapshot` release-linux-x64 3.50.3 from `arxdeus/xcross_gen_snapshot` |
| Engine artifacts | `ios-release/artifacts.zip` for the pinned engine hash |

`build/scripts/paths.sh` holds the pinned versions and SHA-256 checksums. `make setup` downloads missing artifacts into `~/.cache/theos-ios-template` and the SDK/Flutter/Hikari SDK locations. No SDKs, toolchains, engine binaries or caches are stored in this repository.

### Hikari linker compatibility

Hikari's `ld64.lld` links against `libxml2.so.16` (a soname not present on Ubuntu 24.04, which ships `libxml2.so.2`). `make setup` creates a private compatibility link:

```text
$THEOS/toolchain/hikari-llvm20/lib/host-compat/libxml2.so.16 -> /usr/lib/x86_64-linux-gnu/libxml2.so.2
```

The scripts export `LD_LIBRARY_PATH=$HIKARI_BIN/../lib/host-compat` so `ld64.lld` finds it. They also put `$HIKARI_BIN` first on `PATH` and link with `-fuse-ld=lld`; clang then locates its own `ld64.lld` and passes `-arch arm64`, `-platform_version ios 15.0.0 16.4` and `-syslibroot`. Passing `--ld-path=.../ld64.lld` directly fails because clang does not add the platform/arch arguments in that mode.

The HLVM/LLVM toolchain prints `std::mt19937_64 seeded ...` and `Initializing Hikari Core ...` on every invocation. These lines are informational; no obfuscation passes are enabled.

## Theos entry point (`Makefile`)

The first two lines are fixed:

```make
PACKAGE_FORMAT = ipa
ARCHS = arm64
```

Then `config/app.mk` is included. The Makefile:

- finds Theos and the Hikari `bin` directory through `build/scripts/find_*.sh`;
- exports configuration variables and sets `PATH`/`LD_LIBRARY_PATH` for child processes;
- sets `TARGET := iphone:clang:16.5:15.0`, `SDKBINPATH`, `TARGET_CC`, `TARGET_CXX`, `TARGET_LD` to Hikari tools, and `TARGET_CODESIGN` to Theos `ldid`;
- lists sources: `main.m`, `AppDelegate.m`, `at_c.c`, `at_json.cpp`, `at_text.cpp`, `at_platform.mm`;
- disables clang modules with `-fno-modules` for every language (Theos enables modules by default, but the iPhoneOS 16.5 SDK headers are not module-clean under LLVM 20, for example `FileProvider`);
- compiles Objective-C with `-fobjc-arc`, C++20 files with `-std=c++20`, and links with:
  `-F build/flutter/Frameworks -framework Flutter -Wl,-rpath,@executable_path/Frameworks -fuse-ld=lld`;
- includes `$(THEOS_MAKE_PATH)/application.mk`.

Hooks:

| Hook | Script | Purpose |
| --- | --- | --- |
| `before-AppTemplate-all` | `build/scripts/prepare_build.sh` | Run Flutter AOT build and sync `control`. |
| `after-AppTemplate-stage` | `build/scripts/stage_app.sh <staged app>` | Inject `Flutter.framework`, `App.framework`, `Info.plist`, `PkgInfo`; verify bundle. |
| `after-package` | `build/scripts/collect_package.sh` | Copy IPA to `build/out/AppTemplate-<version>-<build>-unsigned.ipa` and validate it. |

The hooks call `bash` explicitly because the scripts use `pipefail` and `BASH_SOURCE`.

`make stage` runs Theos up to staging without packaging. `make package` does the full flow.

## Linux-hosted Flutter iOS AOT build (`build/scripts/flutter_build.py`)

`flutter build ios` needs Xcode for project generation, asset catalogs, codesigning and the iOS `gen_snapshot`. This script reproduces the release AOT pipeline with Linux tools:

1. **Resolve packages** – `flutter pub get` in `app/`.
2. **Kernel** – runs Dart AOT runtime from the Flutter SDK with `frontend_server_aot.dart.snapshot`:
   `--sdk-root <flutter_patched_sdk_product>/ --target=flutter --aot --tfa --target-os ios -Ddart.vm.profile=false -Ddart.vm.product=true --packages app/.dart_tool/package_config.json --output-dill build/flutter/app.dill`, plus the `AT_*` Dart defines from `config/app.mk`.
3. **Assets** – copies `flutter.assets` listed in `pubspec.yaml` into `App.framework/flutter_assets`, adds `MaterialIcons-Regular.otf` when `uses-material-design: true`, encodes `AssetManifest.bin` in Flutter's StandardMessageCodec format, writes `FontManifest.json` and `NOTICES.Z`.
4. **Shaders** – uses Flutter's Linux `impellerc` to compile `ink_sparkle.frag` and `stretch_effect.frag` with `--runtime-stage-metal --iplr`, writing `.frag` and `.frag.spirv` into `flutter_assets/shaders`.
5. **AOT snapshot** – runs the Linux `gen_snapshot`:
   ```text
   gen_snapshot --deterministic \
     --snapshot_kind=app-aot-macho-dylib \
     --macho=build/flutter/App.framework/App \
     --macho-object=build/flutter/app.o \
     --macho-min-os-version=15.0 \
     --macho-rpath=@executable_path/Frameworks,@loader_path/Frameworks \
     --macho-install-name=@rpath/App.framework/App \
     build/flutter/app.dill
   ```
   This produces a real ARM64 Mach-O dylib (not ELF). `llvm-strip -x` strips local symbols.
6. **Metadata and frameworks** – writes `App.framework/Info.plist` from `platform/ios/Resources/AppFrameworkInfo.plist`, renders `build/flutter/Info.plist` and `PkgInfo`, and copies `Flutter.framework` from the cached `ios-release` engine plus the built `App.framework` into `build/flutter/Frameworks/`.

`flutter_build.py` checks that the cached `Flutter.framework/Info.plist` engine revision (`FlutterEngine`) matches the Flutter SDK engine hash before building.

Because the build script writes Dart defines, `AppInfo` reflects `config/app.mk` at runtime without regenerating Dart files.

## Staging and packaging

Theos compiles and links into `.theos/obj/...` and stages `Applications/AppTemplate.app`. Then `stage_app.sh`:

- removes and recreates `Frameworks/`;
- copies `Flutter.framework` and `App.framework` (including `flutter_assets`);
- copies generated `Info.plist` and `PkgInfo`;
- ensures the executable and framework binaries are executable;
- asserts the bundle has the expected files.

Theos's `ipa.mk` zips `Payload/AppTemplate.app` into `packages/com.example.apptemplate_1.0.0.ipa`. `collect_package.sh` copies the newest IPA to `build/out/AppTemplate-1.0.0-1-unsigned.ipa` and runs `validate_ipa.py`.

## IPA validation (`build/scripts/validate_ipa.py`)

The validator checks:

- the archive has exactly one `Payload/*.app` and all entries are under `Payload/`;
- required files: executable, `Info.plist`, `PkgInfo`, both frameworks, `App.framework/Info.plist`, `AssetManifest.bin`, `FontManifest.json`, MaterialIcons font, sample JSON asset, compiled shader;
- `Info.plist`: bundle ID, version, build number, minimum OS version, executable name, package type, launch screen key;
- `App.framework/Info.plist` declares the `App` executable and `FMWK` package type;
- Mach-O parsing for the executable (expects `MH_EXECUTE`), `Flutter.framework/Flutter` and `App.framework/App` (expects `MH_DYLIB`): magic `MH_MAGIC_64` (or a fat binary with an arm64 slice), `CPU_TYPE_ARM64`, iOS platform in `LC_BUILD_VERSION`, no ELF binaries;
- the executable links `Flutter.framework` and has an `@executable_path/Frameworks` rpath; `App.framework/App` has the expected rpath;
- reports whether each Mach-O has an `LC_CODE_SIGNATURE` command.

## Credits

The Linux `gen_snapshot` binary comes from the `xcross_gen_snapshot` project (release 3.50.3). It is downloaded and checksum-verified by `make setup` and is not redistributed in this repository. The overall AOT pipeline follows the structure of Flutter's own iOS release build target, implemented here without Xcode.
