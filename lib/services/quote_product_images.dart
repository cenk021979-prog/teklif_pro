import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../core/quote_product_match.dart';
import '../models/quote.dart';
import '../widgets/products/product_image.dart';
import 'product_service.dart';

/// One per preview. Selections refer to quote rows, not product IDs.
Future<Map<int, Uint8List>> loadQuoteProductImages(Quote quote) async {
  final codes = quote.items.map((item) => item.productCode).toList();
  if (!codes.any((code) => code?.trim().isNotEmpty ?? false)) return {};
  final result = <int, Uint8List>{};
  try {
    final products = await ProductService(includeInactive: true)
        .list()
        .timeout(const Duration(seconds: 10));
    final matches = matchQuoteProducts(codes, products);
    final cache = <int, Uint8List?>{};
    for (final entry in matches.entries) {
      final product = entry.value;
      if (!cache.containsKey(product.id)) {
        final provider = resolveProductImage(productImageSources(product));
        cache[product.id] = provider == null
            ? null
            : await _thumbnail(provider);
      }
      final image = cache[product.id];
      if (image != null) result[entry.key] = image;
    }
  } catch (_) {
    // Printing is still available if the user cannot access the catalogue.
  }
  return result;
}

Future<Uint8List?> _thumbnail(ImageProvider source) async {
  final result = Completer<Uint8List?>();
  final stream = ResizeImage(
    source,
    width: 160,
    height: 160,
    policy: ResizeImagePolicy.fit,
  ).resolve(ImageConfiguration.empty);
  void finish(Uint8List? bytes) {
    if (!result.isCompleted) result.complete(bytes);
  }

  final listener = ImageStreamListener((info, _) async {
    try {
      final data = await info.image.toByteData(format: ui.ImageByteFormat.png);
      finish(data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (_) {
      finish(null);
    } finally {
      info.dispose();
    }
  }, onError: (_, _) => finish(null));
  stream.addListener(listener);
  try {
    return await result.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => null,
    );
  } finally {
    stream.removeListener(listener);
  }
}
