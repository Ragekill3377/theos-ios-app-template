import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final core = ref.watch(nativeCoreProvider);
    final dartVersion = Platform.version.split(' ').first;
    return AppPage(
      title: 'About',
      subtitle: 'Template information, toolchain versions and license.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: AppInfo.displayName,
            leading: const Icon(Icons.info_outline),
            child: Column(
              children: [
                InfoRow(label: 'Version', value: AppInfo.fullVersion),
                InfoRow(label: 'Bundle ID', value: AppInfo.bundleId),
                InfoRow(label: 'Build mode', value: AppInfo.buildMode),
                InfoRow(label: 'Flutter', value: AppInfo.flutterVersion),
                InfoRow(label: 'Dart', value: dartVersion),
                InfoRow(label: 'Native ABI', value: core.available ? '${core.abiVersion()} — ${core.buildInfo()}' : 'unavailable'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Architecture',
            leading: const Icon(Icons.layers_outlined),
            child: const Text(
              'Dart and Flutter provide the UI, state and services. Portable C and C++20 implement data utilities. '
              'Objective-C and Objective-C++ integrate UIKit and Foundation. Theos builds the ARM64 Mach-O app and packages the IPA.',
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'License',
            leading: const Icon(Icons.description_outlined),
            child: const Text(
              'This template is released under the MIT License. Third-party components keep their own licenses: '
              'Flutter (BSD-3-Clause), Theos (GPL-3.0), Hikari LLVM builds, and the prebuilt AOT compiler from xcross_gen_snapshot.',
            ),
          ),
        ],
      ),
    );
  }
}
