import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;


import 'selected_file.dart';

Future<SelectedFile?> pickFileImpl({String accept = '.xlsx'}) async {
  final completer = Completer<SelectedFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept
    ..style.display = 'none';

  input.onchange = (web.Event _) {
    final files = input.files;
    if (files == null || files.length == 0) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final reader = web.FileReader();
    reader.onloadend = (web.Event _) {
      final res = reader.result;
      if (res != null) {
        final buffer = res as JSArrayBuffer;
        final bytes = buffer.toDart.asUint8List();
        if (!completer.isCompleted) {
          completer.complete(SelectedFile(name: file.name, bytes: bytes));
        }
      } else {
        if (!completer.isCompleted) completer.complete(null);
      }
    }.toJS;
    reader.onerror = (web.Event _) {
      if (!completer.isCompleted) completer.complete(null);
    }.toJS;
    reader.readAsArrayBuffer(file);
  }.toJS;

  web.document.body?.append(input);
  input.click();
  input.remove();
  return completer.future;
}
