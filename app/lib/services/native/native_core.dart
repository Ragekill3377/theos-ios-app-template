import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Thrown when a native call fails or the native library is unavailable.
class NativeException implements Exception {
  NativeException(this.code, this.message);

  final int code;
  final String message;

  @override
  String toString() => 'NativeException($code): $message';
}

enum TextTransform { upper(1, 'UPPERCASE'), lower(2, 'lowercase'), reverse(3, 'reverse');

  const TextTransform(this.code, this.label);
  final int code;
  final String label;
}

class TextStatsData {
  const TextStatsData({
    required this.bytes,
    required this.codePoints,
    required this.words,
    required this.lines,
    required this.nonAsciiCodePoints,
  });

  final int bytes;
  final int codePoints;
  final int words;
  final int lines;
  final int nonAsciiCodePoints;
}

class PlatformInfoData {
  const PlatformInfoData({
    required this.deviceModel,
    required this.systemName,
    required this.systemVersion,
    required this.locale,
    required this.bundleIdentifier,
    required this.documentsDirectory,
    required this.physicalMemoryMb,
    required this.processorCount,
  });

  final String deviceModel;
  final String systemName;
  final String systemVersion;
  final String locale;
  final String bundleIdentifier;
  final String documentsDirectory;
  final int physicalMemoryMb;
  final int processorCount;
}

final class _AtTextStats extends Struct {
  @Uint64()
  external int bytes;
  @Uint64()
  external int codePoints;
  @Uint64()
  external int words;
  @Uint64()
  external int lines;
  @Uint64()
  external int nonAsciiCodePoints;
}

final class _AtPlatformInfo extends Struct {
  @Array(128)
  external Array<Uint8> deviceModel;
  @Array(64)
  external Array<Uint8> systemName;
  @Array(64)
  external Array<Uint8> systemVersion;
  @Array(64)
  external Array<Uint8> locale;
  @Array(160)
  external Array<Uint8> bundleIdentifier;
  @Array(1024)
  external Array<Uint8> documentsDirectory;
  @Uint32()
  external int physicalMemoryMb;
  @Uint32()
  external int processorCount;
}

typedef _AbiVersionC = Uint32 Function();
typedef _BuildInfoC = Pointer<Utf8> Function();
typedef _StringFreeC = Void Function(Pointer<Utf8>);
typedef _BufferFreeC = Void Function(Pointer<Void>);
typedef _Crc32C = Uint32 Function(Pointer<Uint8>, Size);
typedef _EncodeC = Int32 Function(Pointer<Uint8>, Size, Pointer<Pointer<Utf8>>);
typedef _DecodeC = Int32 Function(Pointer<Utf8>, Size, Pointer<Pointer<Uint8>>, Pointer<Size>);
typedef _JsonValidateC = Int32 Function(Pointer<Utf8>, Size, Pointer<Uint8>, Size);
typedef _JsonFormatC = Int32 Function(Pointer<Utf8>, Size, Uint32, Pointer<Pointer<Utf8>>);
typedef _JsonMinifyC = Int32 Function(Pointer<Utf8>, Size, Pointer<Pointer<Utf8>>);
typedef _TextStatsC = Int32 Function(Pointer<Utf8>, Size, Pointer<_AtTextStats>);
typedef _TextTransformC = Int32 Function(Pointer<Utf8>, Size, Uint32, Pointer<Pointer<Utf8>>);
typedef _PlatformInfoC = Int32 Function(Pointer<_AtPlatformInfo>);
typedef _ClipboardGetC = Int32 Function(Pointer<Pointer<Utf8>>);
typedef _ClipboardSetC = Int32 Function(Pointer<Utf8>, Size);

/// Low-level Dart FFI bindings for the stable C ABI in native/include/at_native.h.
final class NativeBindings {
  NativeBindings._(DynamicLibrary library)
      : _library = library,
        _abiVersion = library.lookupFunction<_AbiVersionC, _AbiVersionDart>('at_abi_version'),
        _buildInfo = library.lookupFunction<_BuildInfoC, _BuildInfoDart>('at_build_info'),
        _stringFree = library.lookupFunction<_StringFreeC, _StringFreeDart>('at_string_free'),
        _bufferFree = library.lookupFunction<_BufferFreeC, _BufferFreeDart>('at_buffer_free'),
        _crc32 = library.lookupFunction<_Crc32C, _Crc32Dart>('at_crc32'),
        _base64Encode = library.lookupFunction<_EncodeC, _EncodeDart>('at_base64_encode'),
        _base64Decode = library.lookupFunction<_DecodeC, _DecodeDart>('at_base64_decode'),
        _jsonValidate = library.lookupFunction<_JsonValidateC, _JsonValidateDart>('at_json_validate'),
        _jsonFormat = library.lookupFunction<_JsonFormatC, _JsonFormatDart>('at_json_format'),
        _jsonMinify = library.lookupFunction<_JsonMinifyC, _JsonMinifyDart>('at_json_minify'),
        _textStats = library.lookupFunction<_TextStatsC, _TextStatsDart>('at_text_stats'),
        _textTransform = library.lookupFunction<_TextTransformC, _TextTransformDart>('at_text_transform');

  final DynamicLibrary _library;
  final _AbiVersionDart _abiVersion;
  final _BuildInfoDart _buildInfo;
  final _StringFreeDart _stringFree;
  final _BufferFreeDart _bufferFree;
  final _Crc32Dart _crc32;
  final _EncodeDart _base64Encode;
  final _DecodeDart _base64Decode;
  final _JsonValidateDart _jsonValidate;
  final _JsonFormatDart _jsonFormat;
  final _JsonMinifyDart _jsonMinify;
  final _TextStatsDart _textStats;
  final _TextTransformDart _textTransform;

  _PlatformInfoDart? _platformInfo;
  _ClipboardGetDart? _clipboardGet;
  _ClipboardSetDart? _clipboardSet;

  /// Opens the process image on iOS. On the host, set AT_NATIVE_LIB to a
  /// shared library built from native/src for tests and development.
  static NativeBindings open() {
    try {
      if (Platform.isIOS) {
        final bindings = NativeBindings._(DynamicLibrary.process());
        if (bindings.abiVersion() == 0) {
          throw NativeException(7, 'Native ABI reported version 0.');
        }
        return bindings;
      }
      final path = const String.fromEnvironment('AT_NATIVE_LIB').isNotEmpty
          ? const String.fromEnvironment('AT_NATIVE_LIB')
          : Platform.environment['AT_NATIVE_LIB'];
      if (path == null || path.isEmpty) {
        throw NativeException(6, 'AT_NATIVE_LIB is not set. Build the host native library to use FFI off-device.');
      }
      return NativeBindings._(DynamicLibrary.open(path));
    } on NativeException {
      rethrow;
    } catch (error) {
      throw NativeException(6, 'Could not load native symbols: $error');
    }
  }

  int abiVersion() => _abiVersion();

  String buildInfo() => _buildInfo().toDartString();

  String _takeString(Pointer<Utf8> pointer) {
    try {
      return pointer.toDartString();
    } finally {
      _stringFree(pointer);
    }
  }

  T _withUtf8<T>(String value, T Function(Pointer<Utf8> pointer, int length) body) {
    final bytes = utf8.encode(value);
    final pointer = malloc.allocate<Uint8>(bytes.isEmpty ? 1 : bytes.length);
    try {
      pointer.asTypedList(bytes.length).setAll(0, bytes);
      return body(pointer.cast<Utf8>(), bytes.length);
    } finally {
      malloc.free(pointer);
    }
  }

  int crc32(Uint8List data) {
    final pointer = malloc.allocate<Uint8>(data.isEmpty ? 1 : data.length);
    try {
      pointer.asTypedList(data.length).setAll(0, data);
      return _crc32(pointer, data.length);
    } finally {
      malloc.free(pointer);
    }
  }

  String base64Encode(Uint8List data) {
    final input = malloc.allocate<Uint8>(data.isEmpty ? 1 : data.length);
    final output = malloc.allocate<Pointer<Utf8>>(1);
    try {
      input.asTypedList(data.length).setAll(0, data);
      final status = _base64Encode(input, data.length, output);
      _check(status, 'base64 encode');
      return _takeString(output.value);
    } finally {
      malloc.free(input);
      malloc.free(output);
    }
  }

  Uint8List base64Decode(String value) {
    return _withUtf8(value, (pointer, length) {
      final output = malloc.allocate<Pointer<Uint8>>(1);
      final outLength = malloc.allocate<Size>(1);
      try {
        final status = _base64Decode(pointer, length, output, outLength);
        _check(status, 'base64 decode');
        final result = Uint8List.fromList(output.value.asTypedList(outLength.value));
        _bufferFree(output.value.cast<Void>());
        return result;
      } finally {
        malloc.free(output);
        malloc.free(outLength);
      }
    });
  }

  String? jsonValidate(String value) {
    return _withUtf8(value, (pointer, length) {
      const capacity = 512;
      final errorBuffer = malloc.allocate<Uint8>(capacity);
      try {
        final status = _jsonValidate(pointer, length, errorBuffer, capacity);
        if (status == 0) return null;
        if (status == 4) return _cString(errorBuffer, capacity);
        _throwStatus(status, 'JSON validation');
      } finally {
        malloc.free(errorBuffer);
      }
    });
  }

  String jsonFormat(String value, {int indent = 2}) {
    if (indent < 0 || indent > 16) {
      throw NativeException(1, 'Indent must be between 0 and 16.');
    }
    return _withUtf8(value, (pointer, length) {
      final output = malloc.allocate<Pointer<Utf8>>(1);
      try {
        final status = _jsonFormat(pointer, length, indent, output);
        _check(status, 'JSON format');
        return _takeString(output.value);
      } finally {
        malloc.free(output);
      }
    });
  }

  String jsonMinify(String value) {
    return _withUtf8(value, (pointer, length) {
      final output = malloc.allocate<Pointer<Utf8>>(1);
      try {
        final status = _jsonMinify(pointer, length, output);
        _check(status, 'JSON minify');
        return _takeString(output.value);
      } finally {
        malloc.free(output);
      }
    });
  }

  TextStatsData textStats(String value) {
    return _withUtf8(value, (pointer, length) {
      final result = calloc<_AtTextStats>();
      try {
        _check(_textStats(pointer, length, result), 'text statistics');
        return TextStatsData(
          bytes: result.ref.bytes,
          codePoints: result.ref.codePoints,
          words: result.ref.words,
          lines: result.ref.lines,
          nonAsciiCodePoints: result.ref.nonAsciiCodePoints,
        );
      } finally {
        calloc.free(result);
      }
    });
  }

  String textTransform(String value, TextTransform transform) {
    return _withUtf8(value, (pointer, length) {
      final output = malloc.allocate<Pointer<Utf8>>(1);
      try {
        _check(_textTransform(pointer, length, transform.code, output), 'text transform');
        return _takeString(output.value);
      } finally {
        malloc.free(output);
      }
    });
  }

  void _ensurePlatformSymbols() {
    if (_platformInfo != null) return;
    try {
      _platformInfo = _library.lookupFunction<_PlatformInfoC, _PlatformInfoDart>('at_platform_get_info');
      _clipboardGet = _library.lookupFunction<_ClipboardGetC, _ClipboardGetDart>('at_platform_clipboard_get');
      _clipboardSet = _library.lookupFunction<_ClipboardSetC, _ClipboardSetDart>('at_platform_clipboard_set');
    } catch (error) {
      throw NativeException(6, 'Platform services are not available on this build: $error');
    }
  }

  PlatformInfoData platformInfo() {
    _ensurePlatformSymbols();
    final result = calloc<_AtPlatformInfo>();
    try {
      _check(_platformInfo!(result), 'platform info');
      return PlatformInfoData(
        deviceModel: _cArray(result.ref.deviceModel, 128),
        systemName: _cArray(result.ref.systemName, 64),
        systemVersion: _cArray(result.ref.systemVersion, 64),
        locale: _cArray(result.ref.locale, 64),
        bundleIdentifier: _cArray(result.ref.bundleIdentifier, 160),
        documentsDirectory: _cArray(result.ref.documentsDirectory, 1024),
        physicalMemoryMb: result.ref.physicalMemoryMb,
        processorCount: result.ref.processorCount,
      );
    } finally {
      calloc.free(result);
    }
  }

  String clipboardGet() {
    _ensurePlatformSymbols();
    final output = malloc.allocate<Pointer<Utf8>>(1);
    try {
      _check(_clipboardGet!(output), 'clipboard read');
      return _takeString(output.value);
    } finally {
      malloc.free(output);
    }
  }

  void clipboardSet(String value) {
    _ensurePlatformSymbols();
    _withUtf8(value, (pointer, length) {
      _check(_clipboardSet!(pointer, length), 'clipboard write');
      return null;
    });
  }

  void _check(int status, String operation) {
    if (status != 0) {
      _throwStatus(status, operation);
    }
  }

  Never _throwStatus(int status, String operation) {
    final message = switch (status) {
      1 => 'invalid argument',
      2 => 'out of memory',
      3 => 'invalid UTF-8',
      4 => 'invalid JSON',
      5 => 'buffer too small',
      6 => 'unsupported operation',
      _ => 'internal error',
    };
    throw NativeException(status, 'Native $operation failed: $message.');
  }

  static String _cString(Pointer<Uint8> pointer, int capacity) {
    final bytes = <int>[];
    for (var i = 0; i < capacity; i++) {
      final byte = pointer[i];
      if (byte == 0) break;
      bytes.add(byte);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static String _cArray(Array<Uint8> array, int capacity) {
    final bytes = <int>[];
    for (var i = 0; i < capacity; i++) {
      final byte = array[i];
      if (byte == 0) break;
      bytes.add(byte);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }
}

typedef _AbiVersionDart = int Function();
typedef _BuildInfoDart = Pointer<Utf8> Function();
typedef _StringFreeDart = void Function(Pointer<Utf8>);
typedef _BufferFreeDart = void Function(Pointer<Void>);
typedef _Crc32Dart = int Function(Pointer<Uint8>, int);
typedef _EncodeDart = int Function(Pointer<Uint8>, int, Pointer<Pointer<Utf8>>);
typedef _DecodeDart = int Function(Pointer<Utf8>, int, Pointer<Pointer<Uint8>>, Pointer<Size>);
typedef _JsonValidateDart = int Function(Pointer<Utf8>, int, Pointer<Uint8>, int);
typedef _JsonFormatDart = int Function(Pointer<Utf8>, int, int, Pointer<Pointer<Utf8>>);
typedef _JsonMinifyDart = int Function(Pointer<Utf8>, int, Pointer<Pointer<Utf8>>);
typedef _TextStatsDart = int Function(Pointer<Utf8>, int, Pointer<_AtTextStats>);
typedef _TextTransformDart = int Function(Pointer<Utf8>, int, int, Pointer<Pointer<Utf8>>);
typedef _PlatformInfoDart = int Function(Pointer<_AtPlatformInfo>);
typedef _ClipboardGetDart = int Function(Pointer<Pointer<Utf8>>);
typedef _ClipboardSetDart = int Function(Pointer<Utf8>, int);

/// High-level access to the native core. Keeps an explicit availability state
/// so the UI can report a missing library instead of crashing.
class NativeCore {
  NativeCore._(this._bindings, this.loadError);

  final NativeBindings? _bindings;
  final String? loadError;

  bool get available => _bindings != null;

  static NativeCore load() {
    try {
      return NativeCore._(NativeBindings.open(), null);
    } on NativeException catch (error) {
      return NativeCore._(null, error.message);
    }
  }

  NativeBindings get _require {
    final bindings = _bindings;
    if (bindings == null) {
      throw NativeException(6, loadError ?? 'Native library is not available.');
    }
    return bindings;
  }

  int abiVersion() => _require.abiVersion();
  String buildInfo() => _require.buildInfo();
  int crc32(Uint8List data) => _require.crc32(data);
  String base64Encode(Uint8List data) => _require.base64Encode(data);
  Uint8List base64Decode(String value) => _require.base64Decode(value);
  String? jsonValidate(String value) => _require.jsonValidate(value);
  String jsonFormat(String value, {int indent = 2}) => _require.jsonFormat(value, indent: indent);
  String jsonMinify(String value) => _require.jsonMinify(value);
  TextStatsData textStats(String value) => _require.textStats(value);
  String textTransform(String value, TextTransform transform) => _require.textTransform(value, transform);
  PlatformInfoData platformInfo() => _require.platformInfo();
  String clipboardGet() => _require.clipboardGet();
  void clipboardSet(String value) => _require.clipboardSet(value);

  /// Runs real native operations and returns human-readable check results.
  List<String> selfCheck() {
    final results = <String>[];
    results.add('ABI version: ${abiVersion()}');
    results.add('Build info: ${buildInfo()}');
    final crc = crc32(Uint8List.fromList(utf8.encode('123456789')));
    results.add('CRC32("123456789") = 0x${crc.toRadixString(16).toUpperCase()} ${crc == 0xCBF43926 ? 'OK' : 'FAIL'}');
    final encoded = base64Encode(Uint8List.fromList(utf8.encode('app-template')));
    final decoded = utf8.decode(base64Decode(encoded));
    results.add('Base64 round trip: $encoded -> ${decoded == 'app-template' ? 'OK' : 'FAIL'}');
    final error = jsonValidate('{"template": [1, 2, 3]}');
    results.add('JSON validation: ${error == null ? 'OK' : 'FAIL ($error)'}');
    final stats = textStats('Hello native world\nSecond line');
    results.add('Text stats: ${stats.words} words, ${stats.lines} lines ${stats.words == 5 && stats.lines == 2 ? 'OK' : 'FAIL'}');
    return results;
  }
}
