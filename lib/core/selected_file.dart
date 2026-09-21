import 'dart:typed_data';

class SelectedFile {
  final String name;
  final Uint8List bytes;
  final String? path;

  const SelectedFile({
    required this.name,
    required this.bytes,
    this.path,
  });
}
