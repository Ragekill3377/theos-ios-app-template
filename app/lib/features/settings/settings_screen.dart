import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/settings_provider.dart';
import '../../navigation/app_router.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider.select((settings) => settings.themeMode));
    final preferences = ref.watch(preferencesServiceProvider);
    return AppPage(
      title: 'Settings',
      subtitle: 'Settings are stored as JSON in the app Documents directory.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'Appearance',
            leading: const Icon(Icons.palette_outlined),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Theme', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto)),
                    ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (selection) {
                    ref.read(settingsProvider.notifier).setThemeMode(selection.first);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Storage',
            leading: const Icon(Icons.folder_outlined),
            child: InfoRow(label: 'Settings folder', value: preferences.directory.path),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'More',
            leading: const Icon(Icons.more_horiz),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.monitor_heart_outlined),
              title: const Text('Diagnostics'),
              subtitle: const Text('Logs, environment and native self-check'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.diagnostics),
            ),
          ),
        ],
      ),
    );
  }
}
