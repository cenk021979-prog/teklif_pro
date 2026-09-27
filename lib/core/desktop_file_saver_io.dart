import 'dart:io';
import 'dart:typed_data';

Future<String?> saveFileToDownloadsImpl(Uint8List bytes, String filename) async {
  try {
    final userProfile = Platform.environment['USERPROFILE'];
    Directory targetDir;
    if (userProfile != null &&
        Directory('$userProfile\\Downloads').existsSync()) {
      targetDir = Directory('$userProfile\\Downloads');
    } else {
      targetDir = Directory.current;
    }
    final file = File('${targetDir.path}\\$filename');
    await file.writeAsBytes(bytes);
    return file.path;
  } catch (_) {
    return null;
  }
}

Future<void> openFileImpl(String path) async {
  try {
    if (Platform.isWindows) {
      await Process.run('cmd', ['/c', 'start', '', path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [path]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [path]);
    }
  } catch (_) {}
}
