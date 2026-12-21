import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/validators.dart';
import '../../services/http_service.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

class NetworkScreen extends ConsumerStatefulWidget {
  const NetworkScreen({super.key});

  @override
  ConsumerState<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends ConsumerState<NetworkScreen> {
  final TextEditingController _url = TextEditingController(text: 'https://example.com/');
  bool _loading = false;
  HttpResult? _result;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final validation = Validators.url(_url.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    final logger = ref.read(loggerProvider);
    try {
      final result = await ref.read(httpServiceProvider).get(Uri.parse(_url.text.trim()));
      logger.info('GET ${result.uri} -> ${result.statusCode} (${result.byteCount} bytes)');
      if (mounted) {
        setState(() {
          _result = result;
          _loading = false;
        });
      }
    } on HttpException catch (error) {
      logger.warn('GET failed: ${error.message}');
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Request failed: $error';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Network Check',
      subtitle: 'Sends a real HTTP GET request with a size limit, timeout and clear error reporting.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'Request',
            leading: const Icon(Icons.link),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'URL', hintText: 'https://example.com/'),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _send,
                    icon: _loading
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send_outlined),
                    label: Text(_loading ? 'Sending...' : 'Send GET'),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            SectionCard(title: 'Error', leading: const Icon(Icons.error_outline), child: Text(_error!)),
          ],
          if (_result != null) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Response',
              leading: const Icon(Icons.public),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InfoRow(label: 'Status', value: '${_result!.statusCode} ${_result!.reasonPhrase}'),
                  InfoRow(label: 'Content type', value: _result!.contentType),
                  InfoRow(label: 'Downloaded', value: Formatters.bytes(_result!.byteCount)),
                  InfoRow(label: 'Elapsed', value: Formatters.milliseconds(_result!.elapsed.inMilliseconds)),
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 260),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        _result!.preview.isEmpty ? '(empty body)' : _result!.preview,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
