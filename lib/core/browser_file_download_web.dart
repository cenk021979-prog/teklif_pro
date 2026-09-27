import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<bool> downloadPdfFileImpl(Uint8List bytes, String filename) async {
  return downloadFileImpl(bytes, filename, mimeType: 'application/pdf');
}

Future<bool> downloadFileImpl(
  Uint8List bytes,
  String filename, {
  String mimeType = 'application/octet-stream',
}) async {
  final file = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(file);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..style.display = 'none';

  web.document.body?.append(link);
  link.click();
  link.remove();
  return true;
}
