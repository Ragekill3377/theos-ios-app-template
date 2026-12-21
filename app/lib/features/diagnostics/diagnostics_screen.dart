import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/formatters.dart';
import '../../services/native/native_core.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

class DiagnosticsScreen extends ConsumerStatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  ConsumerState<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends ConsumerState<DiagnosticsScreen> {
  List<String> _checks = const [];

  void _runSelfCheck() {
    final core = ref.read(nativeCoreProvider);
    final logger = ref.read(loggerProvider);
    try {
      final results = core.selfCheck();
      setState(() => _checks = results);
      logger.info('Native self-check ran (${results.length} checks)');
    } on NativeException catch (error) {
      setState(() => _checks = ['Native self-check failed: ${error.message}']);
      logger.error('Native self-check failed: ${error.message}');
    }
  }

  Future<void> _copyDiagnostics() async {
    final core = ref.read(nativeCoreProvider);
    final logger = ref.read(loggerProvider);
    final buffer = StringBuffer()
      ..writeln('App: ${AppInfo.displayName} ${AppInfo.fullVersion} (${AppInfo.bundleId})')
      ..writeln('Flutter: ${AppInfo.flutterVersion}, Dart: ${Platform.version}')
      ..writeln('Native available: ${core.available}')
      ..writeln('Native: ${core.available ? core.buildInfo() : core.loadError}')
      ..writeln('Preferences: ${ref.read(preferencesServiceProvider).directory.path}');
    if (_checks.isNotEmpty) {
      buffer
        ..writeln('Self-check:')
        ..writeln(_checks.map((line) => '  $line').join('\n'));
    }
    buffer
      ..writeln('Log:')
      ..writeln(logger.export());
    await ref.read(clipboardServiceProvider).writeText(buffer.toString());
    logger.info('Diagnostics copied to clipboard');
  }

  @override
  Widget build(BuildContext context) {
    final core = ref.watch(nativeCoreProvider);
    final logger = ref.watch(loggerProvider);
    return AppPage(
      title: 'Diagnostics',
      subtitle: 'Environment details, bounded log buffer and a real native self-check.',
      actions: [
        IconButton(
          tooltip: 'Copy diagnostics',
          icon: const Icon(Icons.copy_all_outlined),
          onPressed: _copyDiagnostics,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'Environment',
            leading: const Icon(Icons.tune),
            child: Column(
              children: [
                InfoRow(label: 'App', value: '${AppInfo.displayName} ${AppInfo.fullVersion}'),
                InfoRow(label: 'Bundle ID', value: AppInfo.bundleId),
                InfoRow(label: 'Flutter', value: AppInfo.flutterVersion),
                InfoRow(label: 'Dart', value: Platform.version),
                InfoRow(label: 'Platform', value: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}'),
                InfoRow(label: 'Native core', value: core.available ? core.buildInfo() : (core.loadError ?? 'unavailable')),
                InfoRow(label: 'Workspace', value: ref.watch(preferencesServiceProvider).directory.path),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Native self-check',
            leading: const Icon(Icons.fact_check_outlined),
            trailing: FilledButton.icon(
              onPressed: core.available ? _runSelfCheck : null,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Run'),
            ),
            child: _checks.isEmpty
                ? Text(
                    core.available
                        ? 'Run the self-check to verify CRC-32, Base64, JSON and text operations.'
                        : 'Native core is unavailable in this build.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final check in _checks)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: SelectableText(check, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Application log',
            leading: const Icon(Icons.receipt_long_outlined),
            trailing: TextButton.icon(
              onPressed: logger.clear,
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('Clear'),
            ),
            child: ValueListenableBuilder(
              valueListenable: logger.entries,
              builder: (context, entries, _) {
                if (entries.isEmpty) {
                  return const Text('No log entries yet.');
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: SelectableText(
                          '${Formatters.time(entry.time)} [${entry.level.name.toUpperCase()}] ${entry.message}',
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
