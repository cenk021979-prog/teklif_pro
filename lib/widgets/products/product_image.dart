import 'package:flutter/material.dart';

import '../../core/product_image_path.dart';
import '../../models/product.dart';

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
    final asset = [
      product.imagePath,
      product.sourceImagePath,
      product.imageUrl,
    ].map(productImageAssetPath).whereType<String>().firstOrNull;
    if (asset == null && !showPlaceholder) return const SizedBox.shrink();
    final placeholder = Tooltip(
      message: 'Ürün görseli bulunmuyor',
      child: Icon(
        Icons.image_not_supported_outlined,
        color: Theme.of(context).colorScheme.outline,
        size: size * .35,
      ),
    );
    return Semantics(
      label:
          '${product.catalogName} ürün görseli'
          '${product.hasRepresentativeImage ? ' (temsili)' : ''}',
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
                child: asset == null
                    ? Center(child: placeholder)
                    : Image.asset(
                        asset,
                        fit: BoxFit.contain,
                        width: size,
                        errorBuilder: (_, _, _) => showPlaceholder
                            ? Center(child: placeholder)
                            : const SizedBox.shrink(),
                      ),
              ),
            ),
            if (product.hasRepresentativeImage)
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
