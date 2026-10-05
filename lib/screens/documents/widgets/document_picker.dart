import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart';

enum DocumentSource { camera, gallery, file }

class PickedDocument {
  final Uint8List bytes;
  final String name;

  const PickedDocument({required this.bytes, required this.name});
}

/// Fiş/fatura kaynağı: kamera, galeri veya dosya (PDF / e-Fatura XML /
/// görsel). Testte sahte uygulama verilir.
abstract class DocumentPicker {
  bool get supportsCamera;
  Future<PickedDocument?> pick(DocumentSource source);
}

class PlatformDocumentPicker implements DocumentPicker {
  final ImagePicker _images = ImagePicker();

  static const _typeGroup = XTypeGroup(
    label: 'Fatura / fiş',
    extensions: ['pdf', 'xml', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
    mimeTypes: [
      'application/pdf',
      'application/xml',
      'text/xml',
      'image/jpeg',
      'image/png',
      'image/webp',
      'image/heic',
    ],
    uniformTypeIdentifiers: [
      'com.adobe.pdf',
      'public.xml',
      'public.jpeg',
      'public.png',
      'public.heic',
    ],
  );

  @override
  bool get supportsCamera => _images.supportsImageSource(ImageSource.camera);

  @override
  Future<PickedDocument?> pick(DocumentSource source) async {
    if (source == DocumentSource.file) {
      final file = await openFile(acceptedTypeGroups: const [_typeGroup]);
      if (file == null) return null;
      return PickedDocument(bytes: await file.readAsBytes(), name: file.name);
    }
    // Belge okunaklı kalsın: fotoğraftan daha yüksek çözünürlük.
    final image = await _images.pickImage(
      source: source == DocumentSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 2600,
      imageQuality: 88,
    );
    if (image == null) return null;
    return PickedDocument(bytes: await image.readAsBytes(), name: image.name);
  }
}
