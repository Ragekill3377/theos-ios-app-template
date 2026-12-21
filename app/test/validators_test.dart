import 'package:app_template/core/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('validators accept valid input', () {
    expect(Validators.email('dev@example.com'), isNull);
    expect(Validators.url('https://example.com/path'), isNull);
    expect(Validators.bundleIdentifier('com.example.app'), isNull);
    expect(Validators.fileName('notes-01.txt'), isNull);
  });

  test('validators reject invalid input', () {
    expect(Validators.email('not-an-email'), isNotNull);
    expect(Validators.url('ftp://example.com'), isNotNull);
    expect(Validators.url('example.com'), isNotNull);
    expect(Validators.bundleIdentifier('invalid'), isNotNull);
    expect(Validators.fileName('../secret'), isNotNull);
    expect(Validators.fileName('has space.txt'), isNotNull);
    expect(Validators.required('   '), isNotNull);
  });
}
