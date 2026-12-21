import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/preferences_service.dart';
import '../services/providers.dart';

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.read(preferencesServiceProvider).settings;

  Future<void> setThemeMode(ThemeMode mode) async {
    final preferences = ref.read(preferencesServiceProvider);
    await preferences.setThemeMode(mode);
    state = preferences.settings;
  }
}
