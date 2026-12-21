import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'clipboard_service.dart';
import 'file_service.dart';
import 'http_service.dart';
import 'logger.dart';
import 'native/native_core.dart';
import 'preferences_service.dart';

final nativeCoreProvider = Provider<NativeCore>((ref) => NativeCore.load());

final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  throw StateError('preferencesServiceProvider must be overridden during app startup.');
});

final fileServiceProvider = Provider<FileService>((ref) {
  final preferences = ref.watch(preferencesServiceProvider);
  return FileService(Directory('${preferences.directory.path}/files'));
});

final httpServiceProvider = Provider<HttpService>((ref) => HttpService());

final loggerProvider = Provider<AppLogger>((ref) => AppLogger());

final clipboardServiceProvider = Provider<ClipboardService>((ref) {
  return ClipboardService(ref.watch(nativeCoreProvider));
});
