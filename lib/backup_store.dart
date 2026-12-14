class NativeBackupFile {
  final String name;
  final Future<String> Function() read;
  NativeBackupFile({required this.name, required this.read});
}

Future<String?> saveNativeBackupFile(String filename, String content) async => null;

Future<List<NativeBackupFile>> listNativeBackupFiles() async => [];
