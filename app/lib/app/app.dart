import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../navigation/app_router.dart';
import '../services/providers.dart';
import '../theme/app_theme.dart';
import 'settings_provider.dart';

class AppTemplateApp extends ConsumerStatefulWidget {
  const AppTemplateApp({super.key});

  @override
  ConsumerState<AppTemplateApp> createState() => _AppTemplateAppState();
}

class _AppTemplateAppState extends ConsumerState<AppTemplateApp> {
  late final GoRouter _router = createAppRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    ref.read(loggerProvider).info('Application shell started');
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(settingsProvider.select((settings) => settings.themeMode));
    return MaterialApp.router(
      title: 'App Template',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}
