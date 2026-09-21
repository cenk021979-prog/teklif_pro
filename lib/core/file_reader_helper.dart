import 'file_reader_helper_stub.dart'
    if (dart.library.js_interop) 'file_reader_helper_web.dart'
    if (dart.library.io) 'file_reader_helper_io.dart';
import 'selected_file.dart';

export 'selected_file.dart';

class FileReaderHelper {
  static Future<SelectedFile?> pickExcelFile() {
    return pickFileImpl(accept: '.xlsx');
  }
}
