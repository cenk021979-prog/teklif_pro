import 'package:flutter/material.dart';

import '../../core/local_product_image_store.dart';
import '../../core/product_image_path.dart';
import '../../models/product.dart';

/// Ürünün görsel kaynakları (katalog asset sırası eskisiyle aynı).
List<String?> productImageSources(Product product) => [
  product.imagePath,
  product.sourceImagePath,
  product.imageUrl,
];

/// Kullanıcı görseli (`local:`) hangi alanda olursa olsun katalog görselinin
/// önüne geçer. Bulunamayan yerel dosya katalog orijinaline geri düşer.
ImageProvider? resolveProductImage(
  List<String?> sources, {
  ProductImageStore? store,
}) {
  final imageStore = store ?? ProductImageStore.current;
  for (final source in sources) {
    if (productLocalImageName(source) == null) continue;
    final local = imageStore.providerFor(source);
    if (local != null) return local;
  }
  final asset = sources
      .map(productImageAssetPath)
      .whereType<String>()
      .firstOrNull;
  return asset == null ? null : AssetImage(asset);
}

class ProductImage extends StatelessWidget {
  final Product product;
  final double size;
  final bool showPlaceholder;

  const ProductImage({
    super.key,
    required this.product,
    this.size = 64,
    this.showPlaceholder = true,
  });

  @override
  Widget build(BuildContext context) {
    return ProductImageBox(
      sources: productImageSources(product),
      semanticsLabel: '${product.catalogName} ürün görseli',
      representative: product.hasRepresentativeImage,
      size: size,
      showPlaceholder: showPlaceholder,
    );
  }
}

/// Ürün nesnesine bağlı olmayan görsel kutusu. Form, kaydetmeden önce seçilen
/// yeni görseli de aynı görünümle önizler.
class ProductImageBox extends StatelessWidget {
  final List<String?> sources;
  final String semanticsLabel;
  final bool representative;
  final double size;
  final bool showPlaceholder;
  final ProductImageStore? store;

  const ProductImageBox({
    super.key,
    required this.sources,
    required this.semanticsLabel,
    this.representative = false,
    this.size = 64,
    this.showPlaceholder = true,
    this.store,
  });

  @override
  Widget build(BuildContext context) {
    final image = resolveProductImage(sources, store: store);
    if (image == null && !showPlaceholder) return const SizedBox.shrink();
    final placeholder = Tooltip(
      message: 'Ürün görseli bulunmuyor',
      child: Icon(
        Icons.image_not_supported_outlined,
        color: Theme.of(context).colorScheme.outline,
        size: size * .35,
      ),
    );
    return Semantics(
      label: '$semanticsLabel${representative ? ' (temsili)' : ''}',
      image: true,
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFD8E3EE)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: image == null
                    ? Center(child: placeholder)
                    : Image(
                        image: image,
                        fit: BoxFit.contain,
                        width: size,
                        errorBuilder: (_, _, _) => showPlaceholder
                            ? Center(child: placeholder)
                            : const SizedBox.shrink(),
                      ),
              ),
            ),
            if (representative)
              Container(
                width: double.infinity,
                color: const Color(0xFFEEF3F9),
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  'Temsili',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: size < 80 ? 9 : 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
