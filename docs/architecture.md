# Architecture

This template is one iOS application made of four layers, each in its natural language, joined by Theos at build time and by one C ABI at run time.

```text
┌──────────────────────────────────────────────────────────────┐
│ Flutter app (Dart)                                           │
│ UI, Riverpod state, GoRouter, services, FFI bindings         │
└───────────────────────────┬──────────────────────────────────┘
                            │ dart:ffi (DynamicLibrary.process)
┌───────────────────────────▼──────────────────────────────────┐
│ Stable C ABI: native/include/at_native.h                     │
├──────────────────┬───────────────────┬───────────────────────┤
│ at_c.c (C)       │ at_json.cpp,      │ at_platform.mm        │
│ CRC-32, Base64   │ at_text.cpp       │ (Objective-C++)       │
│                  │ (C++20)           │ UIKit / Foundation    │
├──────────────────┴───────────────────┴───────────────────────┤
│ AppDelegate.m / main.m (Objective-C) + Flutter.framework     │
│ App.framework (Dart AOT snapshot, Mach-O arm64 dylib)        │
└──────────────────────────────────────────────────────────────┘
```

## App bundle layout (inside the IPA)

```text
Payload/AppTemplate.app/
├── AppTemplate                              # ARM64 Mach-O executable linked by Theos
├── Info.plist                               # Generated from platform/ios/Resources/Info.plist.in
├── PkgInfo                                  # APPL????
└── Frameworks/
    ├── Flutter.framework/                   # Flutter engine (from the cached ios-release artifacts)
    │   ├── Flutter                          # ARM64 Mach-O dylib
    │   ├── Info.plist
    │   └── headers/ ...
    └── App.framework/                       # Dart AOT code
        ├── App                              # ARM64 Mach-O dylib from gen_snapshot
        ├── Info.plist
        └── flutter_assets/
            ├── AssetManifest.bin
            ├── FontManifest.json
            ├── NOTICES.Z
            ├── assets/data/...
            ├── fonts/MaterialIcons-Regular.otf
            └── shaders/ink_sparkle.frag, stretch_effect.frag, ...
```

The executable links `Flutter.framework` with `-F build/flutter/Frameworks -framework Flutter -Wl,-rpath,@executable_path/Frameworks`. At launch, `AppDelegate` (subclass of `FlutterAppDelegate`) creates a `UIWindow` with a `FlutterViewController`. The Flutter engine loads `App.framework` and its `flutter_assets`.

## Dart layer (`app/lib`)

| Path | Role |
| --- | --- |
| `main.dart` | Initializes bindings, opens `PreferencesService`, starts `ProviderScope` with an override. |
| `app/app.dart` | `AppTemplateApp` (ConsumerStatefulWidget) with MaterialApp.router, themes, a fresh GoRouter per instance. |
| `app/settings_provider.dart` | Riverpod `NotifierProvider` for `AppSettings`. |
| `navigation/app_router.dart` | Route constants and `createAppRouter()`. |
| `core/app_info.dart` | Compile-time metadata from Dart defines (`AT_*`) injected by the build script. |
| `core/validators.dart`, `core/formatters.dart` | Pure Dart helpers used by UI and tests. |
| `theme/design_tokens.dart`, `theme/app_theme.dart` | Spacing, radius, colors, Material 3 light/dark themes. |
| `widgets/app_page.dart`, `widgets/section_card.dart` | Shared page and card layout. |
| `services/native/native_core.dart` | FFI structs, bindings, `NativeCore` wrapper and `selfCheck()`. |
| `services/preferences_service.dart` | JSON settings file in the Documents directory (or a temp workspace off-device). |
| `services/file_service.dart`, `http_service.dart`, `clipboard_service.dart`, `logger.dart`, `providers.dart` | Local files, HTTP checks, clipboard (native or Flutter fallback), bounded in-memory log, Riverpod providers. |
| `features/home` | Home with application info, native core status, tool list. |
| `features/tools/json_tool_screen.dart` | JSON Studio: validate, format, minify via C++20. |
| `features/tools/text_tool_screen.dart` | Text Lab: UTF-8 stats and transforms via C++20. |
| `features/tools/encoding_screen.dart` | Base64 encode/decode and CRC-32 via C. |
| `features/tools/device_info_screen.dart` | Device info and clipboard via Objective-C++. |
| `features/tools/files_screen.dart` | Read/write text files in the app workspace. |
| `features/tools/network_screen.dart` | Real HTTP GET diagnostics. |
| `features/settings`, `diagnostics`, `about` | Theme settings, logs and self-check, template/license info. |

State uses Riverpod 3 (`flutter_riverpod`), navigation uses `go_router`, and UI imports `package:material_ui/material_ui.dart` (Flutter 3.50 moved Material widgets to that package; importing `package:flutter/material.dart` is deprecated in this Flutter version).

## Native layer (`native/`)

- `at_native.h` is the only contract between Dart and native code. It uses fixed-width integers, opaque handles and `char*`/byte buffers with explicit free functions.
- `at_c.c` is portable C17 with no platform headers. It provides CRC-32 (IEEE), Base64 encode/decode, `at_abi_version` and `at_build_info`.
- `at_json.cpp` is C++20. It parses JSON strictly into a recursive tree of `std::unique_ptr<Value>`, preserves number literals exactly, validates surrogate pairs and control characters, and reports errors with byte offsets.
- `at_text.cpp` is C++20. It validates UTF-8, counts bytes, code points, words, lines and non-ASCII code points, and transforms text to uppercase/lowercase/reversed by code point.
- `at_platform.mm` is Objective-C++ with ARC. It reads `UIDevice`, `NSLocale`, `NSBundle`, `NSProcessInfo`, `NSSearchPathForDirectoriesInDomains` and `sysctlbyname("hw.machine")`, and reads/writes `UIPasteboard.generalPasteboard`. Main-thread-only calls are dispatched safely.

## Platform layer (`platform/ios`)

- `main.m` calls `UIApplicationMain` with `AppDelegate`.
- `AppDelegate.h/.m` imports `<Flutter/Flutter.h>`, subclasses `FlutterAppDelegate` and installs a `FlutterViewController` as the root view controller.
- `Info.plist.in` uses `@PLACEHOLDER@` values filled from `config/app.mk` by the build scripts.

## Why Objective-C and Objective-C++ instead of Swift

The requirement for this template is zero Swift. The Flutter engine and Theos do not require Swift for a plain app without plugins: `FlutterAppDelegate`, `FlutterViewController` and the C engine symbols are usable from Objective-C, and Objective-C++ can mix C++20 with UIKit/Foundation directly. Dart reaches all native code through C symbols resolved from the process image (`DynamicLibrary.process()`), so no method channels, plugin registrants or Swift runtime are needed.

## Data flow for a native call

1. Dart encodes the input as UTF-8 and allocates native memory (`package:ffi` `malloc`/`calloc`).
2. Dart calls a `NativeBindings` wrapper, for example `jsonFormat(value, indent: 2)`.
3. The C ABI function allocates the result with `malloc` and returns a status (`AtStatus`).
4. Dart checks the status, copies the result into Dart memory, and frees the native allocation with `at_string_free` or `at_buffer_free` in a `finally` block.

Failure paths return non-zero `AtStatus` values; Dart converts them into `NativeException` with a readable message. `NativeCore.load()` catches load failures and exposes `available`/`loadError` instead of crashing, so the UI can show a clear "Unavailable" state on hosts without the native library.
