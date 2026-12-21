import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../core/formatters.dart';

enum LogLevel { debug, info, warn, error }

class LogEntry {
  const LogEntry({required this.time, required this.level, required this.message});

  final DateTime time;
  final LogLevel level;
  final String message;

  String format() => '${Formatters.time(time)} [${level.name.toUpperCase()}] $message';
}

/// In-memory diagnostics log with a bounded buffer. Also forwards to dart:developer.
class AppLogger {
  AppLogger({this.capacity = 200});

  final int capacity;
  final ValueNotifier<List<LogEntry>> entries = ValueNotifier<List<LogEntry>>(const []);

  void log(LogLevel level, String message) {
    final entry = LogEntry(time: DateTime.now(), level: level, message: message);
    final next = [entry, ...entries.value];
    if (next.length > capacity) {
      next.removeRange(capacity, next.length);
    }
    entries.value = List.unmodifiable(next);
    developer.log(message, name: 'AppTemplate.${level.name}');
    if (kDebugMode && level != LogLevel.debug) {
      debugPrint('[${level.name.toUpperCase()}] $message');
    }
  }

  void debug(String message) => log(LogLevel.debug, message);
  void info(String message) => log(LogLevel.info, message);
  void warn(String message) => log(LogLevel.warn, message);
  void error(String message) => log(LogLevel.error, message);

  String export() => entries.value.reversed.map((entry) => entry.format()).join('\n');

  void clear() => entries.value = const [];
}
