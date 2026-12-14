import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'backup_store.dart';

Future<String?> saveNativeBackupFile(String filename, String content) async {
  final dir = await getApplicationDocumentsDirectory();
  final bDir = Directory(p.join(dir.path, 'amana_backups'));
  if (!await bDir.exists()) await bDir.create(recursive: true);
  final file = await File(p.join(bDir.path, filename)).writeAsString(content);
  return file.path;
}

Future<List<NativeBackupFile>> listNativeBackupFiles() async {
  final dir = await getApplicationDocumentsDirectory();
  final bDir = Directory(p.join(dir.path, 'amana_backups'));
  if (!await bDir.exists()) return [];
  final files = bDir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();
  files.sort((a, b) => b.path.compareTo(a.path));
  return files
      .map((f) => NativeBackupFile(
            name: p.basename(f.path),
            read: () => f.readAsString(),
          ))
      .toList();
}
