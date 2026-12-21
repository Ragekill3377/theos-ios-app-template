import 'dart:io';

import '../core/validators.dart';

class AppFile {
  const AppFile({required this.name, required this.size, required this.modified});

  final String name;
  final int size;
  final DateTime modified;
}

/// Reads and writes UTF-8 text files inside the app's private workspace.
class FileService {
  FileService(this.directory);

  final Directory directory;

  Future<void> _ensureDirectory() => directory.create(recursive: true);

  File _resolve(String name) {
    final error = Validators.fileName(name);
    if (error != null) {
      throw ArgumentError(error);
    }
    return File('${directory.path}/${name.trim()}');
  }

  Future<List<AppFile>> list() async {
    await _ensureDirectory();
    final entries = <AppFile>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File && !entity.path.endsWith('settings.json')) {
        final stat = await entity.stat();
        entries.add(AppFile(
          name: entity.uri.pathSegments.last,
          size: stat.size,
          modified: stat.modified,
        ));
      }
    }
    entries.sort((a, b) => b.modified.compareTo(a.modified));
    return entries;
  }

  Future<String> read(String name) => _resolve(name).readAsString();

  Future<void> write(String name, String content) async {
    await _ensureDirectory();
    await _resolve(name).writeAsString(content, flush: true);
  }

  Future<void> delete(String name) async {
    final file = _resolve(name);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
