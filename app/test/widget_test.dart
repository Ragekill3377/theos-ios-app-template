import 'dart:io';

import 'package:app_template/app/app.dart';
import 'package:app_template/services/preferences_service.dart';
import 'package:app_template/services/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<PreferencesService> _openTestPreferences(WidgetTester tester) async {
  // Real file I/O must run outside the fake-async test zone.
  final preferences = await tester.runAsync(() async {
    final temp = await Directory.systemTemp.createTemp('app_template_widget_test_');
    addTearDown(() => temp.delete(recursive: true));
    return PreferencesService.open(directory: temp);
  });
  return preferences!;
}

void main() {
  testWidgets('home screen renders and navigates to JSON Studio', (tester) async {
    final preferences = await _openTestPreferences(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [preferencesServiceProvider.overrideWithValue(preferences)],
        child: const AppTemplateApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('App Template'), findsWidgets);
    expect(find.text('JSON Studio'), findsOneWidget);
    expect(find.text('Native core'), findsOneWidget);

    await tester.tap(find.text('JSON Studio'));
    await tester.pumpAndSettle();
    expect(find.text('Load sample'), findsOneWidget);
    expect(find.text('Format'), findsOneWidget);
  });

  testWidgets('theme mode changes through settings', (tester) async {
    final preferences = await _openTestPreferences(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [preferencesServiceProvider.overrideWithValue(preferences)],
        child: const AppTemplateApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(preferences.settings.themeMode, ThemeMode.dark);
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
