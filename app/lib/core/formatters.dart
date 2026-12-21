/// Dependency-free formatting helpers for dates, bytes and durations.
abstract final class Formatters {
  static String twoDigits(int value) => value.toString().padLeft(2, '0');

  static String dateTime(DateTime value) {
    final local = value.toLocal();
    return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
        '${twoDigits(local.hour)}:${twoDigits(local.minute)}:${twoDigits(local.second)}';
  }

  static String time(DateTime value) {
    final local = value.toLocal();
    return '${twoDigits(local.hour)}:${twoDigits(local.minute)}:${twoDigits(local.second)}';
  }

  static String bytes(int count) {
    if (count < 1024) return '$count B';
    if (count < 1024 * 1024) return '${(count / 1024).toStringAsFixed(1)} KB';
    return '${(count / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String milliseconds(int value) => value < 1000 ? '$value ms' : '${(value / 1000).toStringAsFixed(2)} s';

  static String hex32(int value) => '0x${(value & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0').toUpperCase()}';
}
