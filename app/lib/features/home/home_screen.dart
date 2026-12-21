import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_info.dart';
import '../../navigation/app_router.dart';
import '../../services/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

class _Destination {
  const _Destination(this.icon, this.title, this.subtitle, this.route);
  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
}

const List<_Destination> _tools = [
  _Destination(Icons.data_object, 'JSON Studio', 'Validate, format and minify JSON with C++20', Routes.json),
  _Destination(Icons.text_fields, 'Text Lab', 'UTF-8 statistics and transforms with C++20', Routes.text),
  _Destination(Icons.tag, 'Encoding & CRC', 'Base64 and CRC-32 with portable C', Routes.encoding),
  _Destination(Icons.phone_iphone, 'Device & Clipboard', 'UIKit services through Objective-C++ FFI', Routes.device),
  _Destination(Icons.folder_open, 'Local Files', 'Read and write text files in the app workspace', Routes.files),
  _Destination(Icons.cloud_download_outlined, 'Network Check', 'Real HTTP request diagnostics', Routes.network),
];

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final core = ref.watch(nativeCoreProvider);
    final theme = Theme.of(context);
    return AppPage(
      title: AppInfo.displayName,
      subtitle: 'A general-purpose Flutter and native iOS starter that builds on Linux with Theos.',
      actions: [
        IconButton(
          tooltip: 'Settings',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => context.push(Routes.settings),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'Application',
            leading: const Icon(Icons.apps),
            child: Column(
              children: [
                InfoRow(label: 'Name', value: AppInfo.displayName),
                InfoRow(label: 'Bundle ID', value: AppInfo.bundleId),
                InfoRow(label: 'Version', value: AppInfo.fullVersion),
                InfoRow(label: 'Deployment target', value: 'iOS ${AppInfo.deploymentTarget}+'),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SectionCard(
            title: 'Native core',
            leading: Icon(core.available ? Icons.memory : Icons.memory_outlined),
            trailing: Chip(
              label: Text(core.available ? 'Available' : 'Unavailable'),
              avatar: Icon(
                core.available ? Icons.check_circle : Icons.error_outline,
                size: 18,
                color: core.available ? AppColors.success : AppColors.danger,
              ),
            ),
            child: Text(
              core.available
                  ? '${core.buildInfo()}\nABI version ${core.abiVersion()}. Dart reaches C, C++20 and Objective-C++ through one stable C ABI.'
                  : '${core.loadError ?? 'Native library unavailable.'}\nBuild the native library or run on iOS to enable native tools.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Tools', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          for (final tool in _tools) ...[
            _ToolTile(destination: tool),
            const SizedBox(height: AppSpacing.sm),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text('Application', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          const _ToolTile(destination: _Destination(Icons.settings_outlined, 'Settings', 'Theme and storage', Routes.settings)),
          const SizedBox(height: AppSpacing.sm),
          const _ToolTile(destination: _Destination(Icons.monitor_heart_outlined, 'Diagnostics', 'Logs, native self-check and environment', Routes.diagnostics)),
          const SizedBox(height: AppSpacing.sm),
          const _ToolTile(destination: _Destination(Icons.info_outline, 'About', 'Template information and licenses', Routes.about)),
        ],
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.destination});

  final _Destination destination;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => context.push(destination.route),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Icon(destination.icon, color: theme.colorScheme.primary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(destination.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(destination.subtitle, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
