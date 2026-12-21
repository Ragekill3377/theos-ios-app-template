import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/native/native_core.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

class DeviceInfoScreen extends ConsumerStatefulWidget {
  const DeviceInfoScreen({super.key});

  @override
  ConsumerState<DeviceInfoScreen> createState() => _DeviceInfoScreenState();
}

class _DeviceInfoScreenState extends ConsumerState<DeviceInfoScreen> {
  final TextEditingController _clipboardInput = TextEditingController(text: 'Clipboard bridge check');
  late final Future<PlatformInfoData> _infoFuture;
  String? _clipboardResult;

  @override
  void initState() {
    super.initState();
    _infoFuture = Future<PlatformInfoData>(() => ref.read(nativeCoreProvider).platformInfo());
  }

  @override
  void dispose() {
    _clipboardInput.dispose();
    super.dispose();
  }

  Future<void> _writeClipboard() async {
    try {
      await ref.read(clipboardServiceProvider).writeText(_clipboardInput.text);
      if (mounted) {
        setState(() => _clipboardResult = 'Written ${_clipboardInput.text.length} characters.');
      }
      ref.read(loggerProvider).info('Clipboard write requested');
    } on Object catch (error) {
      if (mounted) setState(() => _clipboardResult = 'Write failed: $error');
    }
  }

  Future<void> _readClipboard() async {
    try {
      final value = await ref.read(clipboardServiceProvider).readText();
      if (mounted) setState(() => _clipboardResult = value ?? '(clipboard is empty)');
      ref.read(loggerProvider).info('Clipboard read requested');
    } on Object catch (error) {
      if (mounted) setState(() => _clipboardResult = 'Read failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final core = ref.watch(nativeCoreProvider);
    return AppPage(
      title: 'Device & Clipboard',
      subtitle: 'UIKit, Foundation and UIPasteboard are wrapped in Objective-C++ and exposed over the same C ABI.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'Platform information',
            leading: const Icon(Icons.phone_iphone),
            child: FutureBuilder<PlatformInfoData>(
              future: _infoFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Text(
                    'Platform bridge unavailable on this build.\n${snapshot.error}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  );
                }
                final info = snapshot.data!;
                return Column(
                  children: [
                    InfoRow(label: 'Device model', value: info.deviceModel),
                    InfoRow(label: 'System', value: '${info.systemName} ${info.systemVersion}'),
                    InfoRow(label: 'Locale', value: info.locale),
                    InfoRow(label: 'Bundle ID', value: info.bundleIdentifier),
                    InfoRow(label: 'Processors', value: '${info.processorCount}'),
                    InfoRow(label: 'Memory', value: '${info.physicalMemoryMb} MB'),
                    InfoRow(label: 'Documents', value: info.documentsDirectory),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Clipboard round trip',
            leading: const Icon(Icons.content_paste_outlined),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _clipboardInput,
                  decoration: const InputDecoration(labelText: 'Text to write'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: core.available || !Platform.isIOS ? _writeClipboard : null,
                      icon: const Icon(Icons.upload_outlined),
                      label: const Text('Write'),
                    ),
                    OutlinedButton.icon(
                      onPressed: core.available || !Platform.isIOS ? _readClipboard : null,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Read'),
                    ),
                  ],
                ),
                if (_clipboardResult != null) ...[
                  const SizedBox(height: 8),
                  InfoRow(label: 'Clipboard', value: _clipboardResult!),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
