import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/validators.dart';
import '../../services/file_service.dart';
import '../../services/providers.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_card.dart';

class FilesScreen extends ConsumerStatefulWidget {
  const FilesScreen({super.key});

  @override
  ConsumerState<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends ConsumerState<FilesScreen> {
  final TextEditingController _name = TextEditingController(text: 'notes.txt');
  final TextEditingController _content = TextEditingController(text: 'Hello from the app workspace.\n');
  List<AppFile> _files = const [];
  String? _status;
  bool _loading = true;

  FileService get _service => ref.read(fileServiceProvider);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _name.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final files = await _service.list();
      if (mounted) {
        setState(() {
          _files = files;
          _loading = false;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _status = 'Could not list files: $error';
        });
      }
    }
  }

  Future<void> _save() async {
    final validation = Validators.fileName(_name.text);
    if (validation != null) {
      setState(() => _status = validation);
      return;
    }
    try {
      await _service.write(_name.text.trim(), _content.text);
      ref.read(loggerProvider).info('Saved file ${_name.text.trim()}');
      if (mounted) setState(() => _status = 'Saved ${_name.text.trim()}');
      await _refresh();
    } on Object catch (error) {
      if (mounted) setState(() => _status = 'Save failed: $error');
    }
  }

  Future<void> _open(AppFile file) async {
    try {
      final content = await _service.read(file.name);
      if (mounted) {
        _name.text = file.name;
        _content.text = content;
        setState(() => _status = 'Opened ${file.name}');
      }
    } on Object catch (error) {
      if (mounted) setState(() => _status = 'Open failed: $error');
    }
  }

  Future<void> _delete(AppFile file) async {
    try {
      await _service.delete(file.name);
      ref.read(loggerProvider).info('Deleted file ${file.name}');
      if (mounted) setState(() => _status = 'Deleted ${file.name}');
      await _refresh();
    } on Object catch (error) {
      if (mounted) setState(() => _status = 'Delete failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Local Files',
      subtitle: 'Read and write UTF-8 text files in the app Documents workspace. Paths are validated before access.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'Workspace files',
            leading: const Icon(Icons.folder_open),
            trailing: IconButton(
              tooltip: 'Refresh',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : _files.isEmpty
                    ? const Text('No files yet. Save a file below to create one.')
                    : Column(
                        children: [
                          for (final file in _files)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.description_outlined),
                              title: Text(file.name),
                              subtitle: Text('${Formatters.bytes(file.size)} · ${Formatters.dateTime(file.modified)}'),
                              onTap: () => _open(file),
                              trailing: IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _delete(file),
                              ),
                            ),
                        ],
                      ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Editor',
            leading: const Icon(Icons.edit_note),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'File name', hintText: 'notes.txt'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _content,
                  minLines: 6,
                  maxLines: 14,
                  style: const TextStyle(fontFamily: 'monospace'),
                  decoration: const InputDecoration(labelText: 'Content'),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save'),
                  ),
                ),
                if (_status != null) ...[
                  const SizedBox(height: 4),
                  Text(_status!, style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
