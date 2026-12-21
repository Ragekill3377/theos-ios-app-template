import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'native/native_core.dart';

/// Persisted, user-changeable application settings.
class AppSettings {
  const AppSettings({this.themeMode = ThemeMode.system});

  final ThemeMode themeMode;

  AppSettings copyWith({ThemeMode? themeMode}) {
    return AppSettings(themeMode: themeMode ?? this.themeMode);
  }

  Map<String, Object?> toJson() => {'themeMode': themeMode.name};

  static AppSettings fromJson(Map<String, Object?> json) {
    final name = json['themeMode'];
    final mode = ThemeMode.values.firstWhere(
      (value) => value.name == name,
      orElse: () => ThemeMode.system,
    );
    return AppSettings(themeMode: mode);
  }
}

/// File-backed settings store. Uses the iOS Documents directory through the
/// native platform bridge and falls back to a temporary workspace off-device.
class PreferencesService {
  PreferencesService._(this.directory, this._file, this._settings);

  final Directory directory;
  final File _file;
  AppSettings _settings;

  AppSettings get settings => _settings;

  static Future<PreferencesService> open({Directory? directory}) async {
    final resolved = directory ?? await _resolveDirectory();
    await resolved.create(recursive: true);
    final file = File('${resolved.path}/settings.json');
    var settings = const AppSettings();
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, Object?>) {
          settings = AppSettings.fromJson(decoded);
        }
      } on Object {
        // Corrupt settings fall back to defaults instead of blocking startup.
      }
    }
    return PreferencesService._(resolved, file, settings);
  }

  static Future<Directory> _resolveDirectory() async {
    try {
      final core = NativeCore.load();
      if (core.available) {
        final info = core.platformInfo();
        if (info.documentsDirectory.isNotEmpty) {
          return Directory('${info.documentsDirectory}/AppTemplate');
        }
      }
    } on Object {
      // Fall back to the host workspace below.
    }
    final base = Platform.environment['AT_WORKSPACE_DIR'] ?? Directory.systemTemp.path;
    return Directory('$base/app_template_workspace');
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _settings = _settings.copyWith(themeMode: mode);
    await _save();
  }

  Future<void> _save() async {
    await _file.writeAsString(const JsonEncoder.withIndent('  ').convert(_settings.toJson()));
  }
}
