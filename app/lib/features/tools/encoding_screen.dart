import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../services/native/native_core.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

class EncodingScreen extends ConsumerStatefulWidget {
  const EncodingScreen({super.key});

  @override
  ConsumerState<EncodingScreen> createState() => _EncodingScreenState();
}

class _EncodingScreenState extends ConsumerState<EncodingScreen> {
  final TextEditingController _input = TextEditingController(text: 'App Template: native core');
  String? _output;
  int? _crc;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _encode() {
    final core = ref.read(nativeCoreProvider);
    try {
      final bytes = Uint8List.fromList(utf8.encode(_input.text));
      final encoded = core.base64Encode(bytes);
      setState(() {
        _output = encoded;
        _crc = core.crc32(bytes);
        _error = null;
      });
      ref.read(loggerProvider).info('Base64 encoded ${bytes.length} bytes');
    } on NativeException catch (error) {
      setState(() {
        _error = error.message;
        _output = null;
        _crc = null;
      });
    }
  }

  void _decode() {
    final core = ref.read(nativeCoreProvider);
    try {
      final bytes = core.base64Decode(_input.text.trim());
      setState(() {
        _output = utf8.decode(bytes, allowMalformed: true);
        _crc = core.crc32(bytes);
        _error = null;
      });
      ref.read(loggerProvider).info('Base64 decoded to ${bytes.length} bytes');
    } on NativeException catch (error) {
      setState(() {
        _error = error.message;
        _output = null;
        _crc = null;
      });
    } on FormatException catch (error) {
      setState(() {
        _error = 'Decoded bytes are not valid UTF-8: ${error.message}';
        _output = null;
        _crc = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final core = ref.watch(nativeCoreProvider);
    return AppPage(
      title: 'Encoding & CRC',
      subtitle: 'Base64 and CRC-32 are implemented in portable C and called through FFI.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'Input',
            leading: const Icon(Icons.input),
            child: TextField(
              controller: _input,
              minLines: 3,
              maxLines: 8,
              style: const TextStyle(fontFamily: 'monospace'),
              decoration: const InputDecoration(hintText: 'Plain text to encode or Base64 to decode'),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: core.available ? _encode : null,
                icon: const Icon(Icons.lock_outline),
                label: const Text('Base64 encode'),
              ),
              OutlinedButton.icon(
                onPressed: core.available ? _decode : null,
                icon: const Icon(Icons.lock_open_outlined),
                label: const Text('Base64 decode'),
              ),
            ],
          ),
          if (!core.available) ...[
            const SizedBox(height: 12),
            SectionCard(title: 'Unavailable', child: Text(core.loadError ?? 'Native library is not loaded.')),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            SectionCard(title: 'Error', leading: const Icon(Icons.error_outline), child: Text(_error!)),
          ],
          if (_output != null) ...[
            const SizedBox(height: 12),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SelectableText(_output!, style: const TextStyle(fontFamily: 'monospace')),
                  if (_crc != null) ...[
                    const SizedBox(height: 8),
                    InfoRow(label: 'CRC-32', value: Formatters.hex32(_crc!)),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
