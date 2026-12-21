import 'package:app_template/core/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats bytes', () {
    expect(Formatters.bytes(512), '512 B');
    expect(Formatters.bytes(2048), '2.0 KB');
    expect(Formatters.bytes(3 * 1024 * 1024), '3.00 MB');
  });

  test('formats CRC-32 as padded hexadecimal', () {
    expect(Formatters.hex32(0xCBF43926), '0xCBF43926');
    expect(Formatters.hex32(0x1a), '0x0000001A');
  });

  test('formats durations', () {
    expect(Formatters.milliseconds(250), '250 ms');
    expect(Formatters.milliseconds(1500), '1.50 s');
  });
}
