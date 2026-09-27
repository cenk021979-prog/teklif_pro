import 'dart:typed_data';

import 'desktop_file_saver_stub.dart'
    if (dart.library.io) 'desktop_file_saver_io.dart';

class DesktopFileSaver {
  static Future<String?> saveFileToDownloads(
    Uint8List bytes,
    String filename,
  ) {
    return saveFileToDownloadsImpl(bytes, filename);
  }

  static Future<void> openFile(String path) {
    return openFileImpl(path);
  }
}
