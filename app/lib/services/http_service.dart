import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class HttpResult {
  const HttpResult({
    required this.uri,
    required this.statusCode,
    required this.reasonPhrase,
    required this.contentType,
    required this.byteCount,
    required this.elapsed,
    required this.preview,
  });

  final Uri uri;
  final int statusCode;
  final String reasonPhrase;
  final String contentType;
  final int byteCount;
  final Duration elapsed;
  final String preview;
}

class HttpException implements Exception {
  HttpException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Real HTTP client built on dart:io. No mock transport is used.
class HttpService {
  static const int _maxBytes = 512 * 1024;

  Future<HttpResult> get(Uri uri, {Duration timeout = const Duration(seconds: 15)}) async {
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw HttpException('Only http and https URLs are supported.');
    }
    final client = HttpClient()..connectionTimeout = timeout;
    final stopwatch = Stopwatch()..start();
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'AppTemplate/1.0 (Flutter Theos template)');
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      final response = await request.close().timeout(timeout);
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(timeout)) {
        final remaining = _maxBytes - builder.length;
        if (remaining <= 0) break;
        builder.add(chunk.length > remaining ? chunk.sublist(0, remaining) : chunk);
      }
      final bytes = builder.takeBytes();
      stopwatch.stop();
      return HttpResult(
        uri: uri,
        statusCode: response.statusCode,
        reasonPhrase: response.reasonPhrase,
        contentType: response.headers.value(HttpHeaders.contentTypeHeader) ?? 'unknown',
        byteCount: bytes.length,
        elapsed: stopwatch.elapsed,
        preview: utf8.decode(bytes, allowMalformed: true),
      );
    } on TimeoutException {
      throw HttpException('Request timed out after ${timeout.inSeconds} seconds.');
    } on SocketException catch (error) {
      throw HttpException('Network error: ${error.message}');
    } on HandshakeException catch (error) {
      throw HttpException('TLS error: ${error.message}');
    } finally {
      client.close(force: true);
    }
  }
}
