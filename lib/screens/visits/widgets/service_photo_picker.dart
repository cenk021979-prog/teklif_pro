import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Seçilen fotoğraf: önizleme ve yükleme için bayt + ad.
class PickedPhoto {
  final Uint8List bytes;
  final String name;

  const PickedPhoto({required this.bytes, required this.name});
}

/// Kamera/galeri erişimi. Testte sahte uygulama verilir; desteklenmeyen
/// platformda kamera seçeneği gösterilmez (çalışıyormuş gibi davranılmaz).
abstract class ServicePhotoPicker {
  bool get supportsCamera;
  Future<List<PickedPhoto>> pick({required bool camera});
}

class ImagePickerServicePhotoPicker implements ServicePhotoPicker {
  final ImagePicker _picker = ImagePicker();

  @override
  bool get supportsCamera => _picker.supportsImageSource(ImageSource.camera);

  @override
  Future<List<PickedPhoto>> pick({required bool camera}) async {
    // Boyut ve kalite sınırı: sunucu 10 MB üstünü reddeder.
    const maxWidth = 2048.0;
    const quality = 82;
    final files = camera
        ? [
            ?await _picker.pickImage(
              source: ImageSource.camera,
              maxWidth: maxWidth,
              imageQuality: quality,
            ),
          ]
        : await _picker.pickMultiImage(
            maxWidth: maxWidth,
            imageQuality: quality,
          );
    return [
      for (final file in files)
        PickedPhoto(bytes: await file.readAsBytes(), name: file.name),
    ];
  }
}
