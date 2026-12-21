import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/native/native_core.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

const String _sampleJson =
    '{"app":"App Template","native":["C","C++20"],"enabled":true,"items":[1,2,3],"meta":{"score":98.5}}';

class JsonToolScreen extends ConsumerStatefulWidget {
  const JsonToolScreen({super.key});

  @override
  ConsumerState<JsonToolScreen> createState() => _JsonToolScreenState();
}

class _JsonToolScreenState extends ConsumerState<JsonToolScreen> {
  final TextEditingController _input = TextEditingController(text: _sampleJson);
  String? _output;
  String? _error;
  int _indent = 2;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _run(String action) {
    final core = ref.read(nativeCoreProvider);
    final logger = ref.read(loggerProvider);
    try {
      final source = _input.text;
      switch (action) {
        case 'validate':
          final error = core.jsonValidate(source);
          setState(() {
            _error = error;
            _output = error == null ? 'Valid JSON.' : null;
          });
          logger.info(error == null ? 'JSON validation passed' : 'JSON validation failed: $error');
        case 'format':
          final formatted = core.jsonFormat(source, indent: _indent);
          setState(() {
            _output = formatted;
            _error = null;
          });
          logger.info('JSON formatted (${formatted.length} chars)');
        case 'minify':
          final minified = core.jsonMinify(source);
          setState(() {
            _output = minified;
            _error = null;
          });
          logger.info('JSON minified (${minified.length} chars)');
      }
    } on NativeException catch (error) {
      setState(() {
        _error = error.message;
        _output = null;
      });
      logger.error('JSON $action failed: ${error.message}');
    } on Object catch (error) {
      setState(() {
        _error = error.toString();
        _output = null;
      });
      logger.error('JSON $action failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final core = ref.watch(nativeCoreProvider);
    return AppPage(
      title: 'JSON Studio',
      subtitle: 'Strict JSON validation, pretty-printing and minification run in the C++20 native core.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!core.available) _UnavailableNotice(message: core.loadError),
          SectionCard(
            title: 'Input',
            leading: const Icon(Icons.edit_outlined),
            trailing: TextButton(
              onPressed: () => setState(() {
                _input.text = _sampleJson;
                _output = null;
                _error = null;
              }),
              child: const Text('Load sample'),
            ),
            child: TextField(
              controller: _input,
              minLines: 8,
              maxLines: 16,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: const InputDecoration(hintText: 'Paste JSON here'),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: core.available ? () => _run('format') : null,
                icon: const Icon(Icons.format_align_left),
                label: const Text('Format'),
              ),
              OutlinedButton.icon(
                onPressed: core.available ? () => _run('minify') : null,
                icon: const Icon(Icons.compress),
                label: const Text('Minify'),
              ),
              OutlinedButton.icon(
                onPressed: core.available ? () => _run('validate') : null,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Validate'),
              ),
              DropdownButton<int>(
                value: _indent,
                onChanged: (value) => setState(() => _indent = value ?? 2),
                items: const [
                  DropdownMenuItem(value: 2, child: Text('Indent 2')),
                  DropdownMenuItem(value: 4, child: Text('Indent 4')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_error != null)
            SectionCard(
              title: 'Error',
              leading: const Icon(Icons.error_outline),
              child: SelectableText(_error!, style: const TextStyle(fontFamily: 'monospace')),
            ),
          if (_output != null) ...[
            SectionCard(
              title: 'Result',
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
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SelectableText(_output!, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnavailableNotice extends StatelessWidget {
  const _UnavailableNotice({required this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        title: 'Native core unavailable',
        leading: const Icon(Icons.warning_amber_outlined),
        child: Text(message ?? 'Build and link the native library to enable this tool on this platform.'),
      ),
    );
  }
}
