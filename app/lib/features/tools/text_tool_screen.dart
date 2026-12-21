import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/native/native_core.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

const String _sampleText = 'Native code, Dart UI.\nOne stable C ABI — UTF-8 safe.';

class TextToolScreen extends ConsumerStatefulWidget {
  const TextToolScreen({super.key});

  @override
  ConsumerState<TextToolScreen> createState() => _TextToolScreenState();
}

class _TextToolScreenState extends ConsumerState<TextToolScreen> {
  final TextEditingController _input = TextEditingController(text: _sampleText);
  TextTransform _transform = TextTransform.upper;
  TextStatsData? _stats;
  String? _output;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _analyze() {
    final core = ref.read(nativeCoreProvider);
    final logger = ref.read(loggerProvider);
    try {
      final stats = core.textStats(_input.text);
      setState(() {
        _stats = stats;
        _error = null;
      });
      logger.info('Text analyzed: ${stats.words} words, ${stats.lines} lines');
    } on NativeException catch (error) {
      setState(() {
        _error = error.message;
        _stats = null;
      });
      logger.error('Text analysis failed: ${error.message}');
    }
  }

  void _applyTransform() {
    final core = ref.read(nativeCoreProvider);
    final logger = ref.read(loggerProvider);
    try {
      final result = core.textTransform(_input.text, _transform);
      setState(() {
        _output = result;
        _error = null;
      });
      logger.info('Text transformed: ${_transform.label}');
    } on NativeException catch (error) {
      setState(() {
        _error = error.message;
        _output = null;
      });
      logger.error('Text transform failed: ${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final core = ref.watch(nativeCoreProvider);
    return AppPage(
      title: 'Text Lab',
      subtitle: 'UTF-8 code-point statistics and transforms implemented in C++20.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'Input',
            leading: const Icon(Icons.notes_outlined),
            trailing: TextButton(
              onPressed: () => setState(() {
                _input.text = _sampleText;
                _stats = null;
                _output = null;
                _error = null;
              }),
              child: const Text('Load sample'),
            ),
            child: TextField(
              controller: _input,
              minLines: 5,
              maxLines: 12,
              decoration: const InputDecoration(hintText: 'Enter text to analyze'),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: core.available ? _analyze : null,
                icon: const Icon(Icons.analytics_outlined),
                label: const Text('Analyze'),
              ),
              SegmentedButton<TextTransform>(
                segments: [
                  for (final transform in TextTransform.values)
                    ButtonSegment(value: transform, label: Text(transform.label)),
                ],
                selected: {_transform},
                onSelectionChanged: (selection) => setState(() => _transform = selection.first),
              ),
              OutlinedButton.icon(
                onPressed: core.available ? _applyTransform : null,
                icon: const Icon(Icons.auto_fix_high_outlined),
                label: const Text('Transform'),
              ),
            ],
          ),
          if (!core.available) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Native core unavailable',
              leading: const Icon(Icons.warning_amber_outlined),
              child: Text(core.loadError ?? 'Native library is not loaded.'),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Error',
              leading: const Icon(Icons.error_outline),
              child: Text(_error!),
            ),
          ],
          if (_stats != null) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Statistics',
              leading: const Icon(Icons.bar_chart),
              child: Column(
                children: [
                  InfoRow(label: 'Bytes', value: '${_stats!.bytes}'),
                  InfoRow(label: 'Code points', value: '${_stats!.codePoints}'),
                  InfoRow(label: 'Words', value: '${_stats!.words}'),
                  InfoRow(label: 'Lines', value: '${_stats!.lines}'),
                  InfoRow(label: 'Non-ASCII', value: '${_stats!.nonAsciiCodePoints}'),
                ],
              ),
            ),
          ],
          if (_output != null) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Transformed (${_transform.label})',
              leading: const Icon(Icons.output_outlined),
              trailing: TextButton.icon(
                onPressed: () async {
                  await ref.read(clipboardServiceProvider).writeText(_output!);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
                  }
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy'),
              ),
              child: SelectableText(_output!),
            ),
          ],
        ],
      ),
    );
  }
}
