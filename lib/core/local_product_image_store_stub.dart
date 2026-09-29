import 'dart:typed_data';

import 'package:flutter/painting.dart';

import 'local_product_image_store.dart';
import 'selected_file.dart';

/// Web/dosya sistemi olmayan platformlarda görsel ekleme kapalıdır.
ProductImageStore createProductImageStore() => _UnsupportedProductImageStore();

class _UnsupportedProductImageStore extends ProductImageStore {
  @override
  bool get supported => false;

  @override
  Future<SelectedFile?> pickImage() async => null;

  @override
  Future<String> saveBytes(String originalName, Uint8List bytes) async {
    throw const ProductImageException(
      'Bu platformda ürün görseli eklenemiyor.',
    );
  }

  @override
  ImageProvider? providerFor(String? ref) => null;
}
