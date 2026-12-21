import 'dart:convert';
import 'dart:typed_data';

import 'package:app_template/services/native/native_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NativeCore core;

  setUpAll(() {
    core = NativeCore.load();
    expect(core.available, isTrue, reason: 'Run via build/scripts/run_tests.sh with AT_NATIVE_LIB set. ${core.loadError ?? ''}');
  });

  test('ABI and build identity are exposed', () {
    expect(core.abiVersion(), 1);
    expect(core.buildInfo(), contains('at-native'));
  });

  test('CRC-32 matches the IEEE check value', () {
    final data = Uint8List.fromList(utf8.encode('123456789'));
    expect(core.crc32(data), 0xCBF43926);
    expect(core.crc32(Uint8List(0)), 0);
  });

  test('Base64 encode and decode round trip binary data', () {
    final data = Uint8List.fromList(List.generate(256, (i) => i));
    final encoded = core.base64Encode(data);
    expect(encoded.length, ((256 + 2) ~/ 3) * 4);
    expect(core.base64Decode(encoded), data);
    expect(utf8.decode(core.base64Decode('QXBwIFRlbXBsYXRl')), 'App Template');
  });

  test('Base64 decode rejects invalid input with a native error', () {
    expect(() => core.base64Decode('not base64!'), throwsA(isA<NativeException>()));
    expect(() => core.base64Decode('QQ='), throwsA(isA<NativeException>()));
  });

  test('JSON validation reports offset for invalid input', () {
    expect(core.jsonValidate('{"ok": [1, 2, 3]}'), isNull);
    final error = core.jsonValidate('{"ok": }');
    expect(error, isNotNull);
    expect(error, contains('offset'));
  });

  test('JSON format and minify preserve data and numbers', () {
    const source = '{"b":1,"a":[true,false,null,{"n":98.50,"exp":1e3}],"text":"line\\nquote\\""}';
    final formatted = core.jsonFormat(source, indent: 2);
    expect(formatted, contains('\n  "b": 1,'));
    expect(formatted, contains('98.50'));
    expect(formatted, contains('1e3'));
    final minified = core.jsonMinify(formatted);
    expect(minified, source);
  });

  test('JSON formatter rejects malformed documents', () {
    expect(() => core.jsonFormat('{"a": 1,}'), throwsA(isA<NativeException>()));
    expect(() => core.jsonFormat('[1, 2'), throwsA(isA<NativeException>()));
    expect(() => core.jsonFormat('{"a": "\\uD800"}'), throwsA(isA<NativeException>()));
  });

  test('text stats count UTF-8 code points, words and lines', () {
    final stats = core.textStats('Hello native world\ncafé 🚀');
    expect(stats.bytes, utf8.encode('Hello native world\ncafé 🚀').length);
    expect(stats.codePoints, 'Hello native world\ncafé 🚀'.runes.length);
    expect(stats.words, 5);
    expect(stats.lines, 2);
    expect(stats.nonAsciiCodePoints, 2);
  });

  test('text transform handles case and code-point reversal', () {
    expect(core.textTransform('Abc xyz', TextTransform.upper), 'ABC XYZ');
    expect(core.textTransform('Abc xyz', TextTransform.lower), 'abc xyz');
    expect(core.textTransform('héllo', TextTransform.reverse), 'olléh');
  });

  test('unescaped control characters in JSON strings are rejected', () {
    final error = core.jsonValidate('"\u0000"');
    expect(error, isNotNull);
    expect(core.textTransform('ok', TextTransform.upper), 'OK');
  });

  test('self-check passes on the host native library', () {
    final results = core.selfCheck();
    expect(results.length, 6);
    expect(results.where((line) => line.endsWith('FAIL')), isEmpty);
  });
}
