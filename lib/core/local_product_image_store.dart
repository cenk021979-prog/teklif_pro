import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import 'local_product_image_store_stub.dart'
    if (dart.library.io) 'local_product_image_store_io.dart';
import 'selected_file.dart';

class ProductImageException implements Exception {
  final String message;
  const ProductImageException(this.message);

  @override
  String toString() => message;
}

/// Ürün görselleri için yerel-öncelikli (local-first) depo.
///
/// Seçilen dosya yalnız uygulamanın kendi klasörüne kopyalanır; DB'ye sadece
/// `local:<dosya>` referansı yazılır. Sunucuya dosya yüklenmez, mevcut
/// katalog görsellerine (`assets/product_images*`) dokunulmaz.
abstract class ProductImageStore {
  static const maxBytes = 5 * 1024 * 1024;

  /// Uygulama genelinde kullanılan depo. Testlerde değiştirilebilir.
  static ProductImageStore current = createProductImageStore();

  bool get supported;

  /// Kullanıcıya dosya seçtirir; iptalde null.
  Future<SelectedFile?> pickImage();

  /// Doğrulanmış görsel baytlarını depoya yazar ve `local:<dosya>` döndürür.
  Future<String> saveBytes(String originalName, Uint8List bytes);

  /// `local:<dosya>` referansı için ImageProvider; dosya yoksa null.
  ImageProvider? providerFor(String? ref);

  Future<String?> pickAndStore() async {
    final file = await pickImage();
    if (file == null) return null;
    return saveBytes(file.name, file.bytes);
  }
}

/// Uzantıya değil dosya imzasına (magic bytes) bakar; uzantıyı imzadan üretir.
/// Geçersiz/aşırı büyük dosyalar Türkçe mesajlı [ProductImageException] fırlatır.
String validatedImageExtension(String originalName, Uint8List bytes) {
  if (bytes.isEmpty) {
    throw const ProductImageException('Seçilen görsel dosyası boş.');
  }
  if (bytes.length > ProductImageStore.maxBytes) {
    throw const ProductImageException('Görsel en fazla 5 MB olabilir.');
  }
  bool startsWith(List<int> sig) =>
      bytes.length >= sig.length &&
      List.generate(sig.length, (i) => bytes[i] == sig[i]).every((ok) => ok);
  if (startsWith(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (startsWith(const [0xFF, 0xD8, 0xFF])) return 'jpg';
  if (bytes.length > 12 &&
      startsWith(const [0x52, 0x49, 0x46, 0x46]) &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'webp';
  }
  throw const ProductImageException(
    'Yalnızca PNG, JPG veya WEBP görsel eklenebilir.',
  );
}

/// Kullanıcı dosya adına güvenilmez; depodaki ad rastgele üretilir.
String generateLocalImageFileName(String extension) {
  final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final rand = Random.secure().nextInt(0x7FFFFFFF).toRadixString(36);
  return 'u$stamp$rand.$extension';
}
