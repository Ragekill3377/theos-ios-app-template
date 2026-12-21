# Native FFI and adding modules

Dart talks to native code through `dart:ffi` and one C header, `native/include/at_native.h`. On iOS the symbols live in the app executable, so Dart uses `DynamicLibrary.process()`. On Linux hosts and in tests, the same sources are compiled into `build/host/libatnative.so` and opened by path through `AT_NATIVE_LIB`.

## The C ABI

All exported functions are `extern "C"` and use C-compatible types:

- Status codes: `AtStatus` (`AT_OK = 0`, invalid argument, out of memory, invalid UTF-8, JSON syntax, buffer too small, unsupported, internal).
- Text stats: `AtTextStats` (`uint64_t` bytes, code points, words, lines, non-ASCII code points).
- Platform info: `AtPlatformInfo` (fixed-size UTF-8 char arrays plus `physical_memory_mb` and `processor_count`).
- Strings returned through out parameters are heap-allocated and released with `at_string_free`; byte buffers with `at_buffer_free`. Passing `NULL` to either free function is safe.

Functions:

| Function | Language | Purpose |
| --- | --- | --- |
| `at_abi_version`, `at_build_info` | C | ABI version (1) and build identity. |
| `at_crc32` | C | IEEE 802.3 CRC-32. |
| `at_base64_encode`, `at_base64_decode` | C | Standard Base64 with padding; rejects malformed input. |
| `at_json_validate` | C++20 | Strict validation; returns syntax error text with byte offset. |
| `at_json_format`, `at_json_minify` | C++20 | Pretty-print with 0-16 spaces of indent, or minify; preserves number literal text. |
| `at_text_stats` | C++20 | UTF-8 validation and statistics. |
| `at_text_transform` | C++20 | Uppercase, lowercase, or reverse by Unicode code point. |
| `at_platform_get_info` | Objective-C++ | Device model (`hw.machine`), system name/version, locale, bundle ID, Documents directory, memory, CPU count. |
| `at_platform_clipboard_get`, `at_platform_clipboard_set` | Objective-C++ | Read/write `UIPasteboard.generalPasteboard.string`. |

The platform functions exist only in `at_platform.mm` (iOS builds). On Linux the shared test library does not contain them, and the Dart wrapper throws `NativeException(6, ...)` if they are called off-device.

## Dart side (`app/lib/services/native/native_core.dart`)

- `NativeBindings.open()` selects `DynamicLibrary.process()` on iOS and `DynamicLibrary.open(path)` elsewhere. The host path comes from the `AT_NATIVE_LIB` compile-time define (passed by `run_tests.sh` via `--dart-define`) or the `AT_NATIVE_LIB` environment variable.
- Typedef pairs declare each C signature and its Dart equivalent.
- `NativeBindings` looks up all portable functions in its constructor. Platform functions are looked up lazily on first use.
- Inputs are encoded as UTF-8 into `package:ffi` allocations. Outputs are copied to Dart strings/lists and freed in `finally` blocks.
- `NativeCore` wraps the bindings and never throws during load: it records `available` and `loadError`, and `_require` throws a `NativeException` for calls when unavailable. `selfCheck()` runs real operations (ABI, build info, CRC-32, Base64 round trip, JSON validation, text stats) for the Diagnostics screen and tests.

## Adding a new native function

1. **Declare** the function in `native/include/at_native.h` inside the `extern "C"` block. Reuse `AtStatus` for error returns and document ownership for returned memory.
2. **Implement** it in the appropriate file:
   - portable C in `native/src/at_c.c`;
   - C++20 in `native/src/at_json.cpp` or `native/src/at_text.cpp` (or a new `.cpp` added to `Makefile`);
   - UIKit/Foundation in `native/src/at_platform.mm`.
   Avoid C++ exceptions crossing the C ABI; catch them inside the implementation and return `AT_ERR_INTERNAL`. Use `std::string`/`std::vector` locally and copy results into `malloc` buffers for the caller.
3. **Add new sources** to `$(APP_NAME)_FILES` in the root `Makefile` (and `$(APP_NAME)_CCFLAGS`/`_OBJCCFLAGS` already include `-I native/include -std=c++20`). New frameworks go into `$(APP_NAME)_FRAMEWORKS`.
4. **Bind in Dart** in `app/lib/services/native/native_core.dart`: add C and Dart typedefs, look up the symbol in `NativeBindings`, and add a wrapper method on `NativeBindings`/`NativeCore` with UTF-8 handling and proper frees.
5. **Test on the host**: add checks to `tests/native/native_tests.cpp` for portable C/C++ functions, and Dart tests to `app/test/native_ffi_test.dart` (or a new test file) for the FFI path.
6. Run `make test` and `make package`.

### Adding a new Objective-C class or view controller

Add `.m`/`.h` files under `platform/ios/Sources` and list the `.m` files in `Makefile`. Objective-C files are compiled with ARC (`-fobjc-arc`). To call Objective-C from Dart, expose plain C functions from an Objective-C++ (`.mm`) file, as `at_platform.mm` does. Do not add Swift files; the build does not use a Swift toolchain or runtime.

## Flutter plugins

No Flutter plugins are wired into this template. Plugins that include iOS code usually bring Swift sources or CocoaPods dependencies. Because this toolchain has no Swift compiler, prefer native code exposed through the C ABI. Pure Dart packages (for example `ffi`, `flutter_riverpod`, `go_router`, `material_ui`) work normally. Platform channels would also work if you write the iOS side in Objective-C, since `FlutterViewController` provides the binary messenger, but the template's FFI approach is simpler and synchronous.

## Host testing

`build/scripts/run_tests.sh`:

1. Uses `/usr/bin/clang` and `/usr/bin/clang++` (or `HOST_CC`/`HOST_CXX`) to avoid Hikari, which is an iOS cross-compiler.
2. Compiles `at_c.c`, `at_json.cpp`, `at_text.cpp` into `build/host/libatnative.so`. The shared library is linked with `clang++` so the C++ runtime is included.
3. Compiles and runs `tests/native/native_tests.cpp` against the same objects.
4. Runs `flutter test` in `app/` with `AT_NATIVE_LIB` passed both as `--dart-define` and as an environment variable.

The native tests cover ABI identity, CRC-32 check value, Base64 round trip and rejection cases, JSON validation/format/minify with number preservation, UTF-8 statistics (including emoji and accented characters), transforms and invalid UTF-8/argument errors.
