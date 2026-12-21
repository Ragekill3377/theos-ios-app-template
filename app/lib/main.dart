import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'services/preferences_service.dart';
import 'services/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await PreferencesService.open();
  runApp(
    ProviderScope(
      overrides: [preferencesServiceProvider.overrideWithValue(preferences)],
      child: const AppTemplateApp(),
    ),
  );
}
