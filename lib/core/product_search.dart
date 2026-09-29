import '../models/product.dart';

/// Uses the same Turkish folding and all-token matching as catalog API search.
String normalizeProductSearch(String value) => value
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('ş', 's')
    .replaceAll('ğ', 'g')
    .replaceAll('ü', 'u')
    .replaceAll('ö', 'o')
    .replaceAll('ç', 'c');

bool matchesProductSearch(Product product, String query) {
  final tokens = normalizeProductSearch(
    query,
  ).split(RegExp(r'\s+')).where((token) => token.isNotEmpty);
  final text = normalizeProductSearch(
    [
      product.name,
      product.presentationCode,
      product.presentationBrand,
      product.catalogName,
      product.displayName ?? '',
      product.offerDescription ?? '',
      product.sku,
      product.barcode ?? '',
      product.brand ?? '',
      product.supplier ?? '',
      product.category ?? '',
      product.subCategory ?? '',
      product.deviceType ?? '',
      product.technology ?? '',
      product.description ?? '',
      product.typeLabel,
      ...?product.tags,
      ...?product.matchCodes,
    ].join(' '),
  );
  return tokens.every(text.contains);
}
