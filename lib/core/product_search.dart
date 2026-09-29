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

/// Teklif satırındaki ürün arama kutusu için: [matchesProductSearch] ile
/// eşleşenleri model koduna yakınlığa göre sıralar ve ilk [limit] sonucu verir.
/// Boş sorgu sonuç döndürmez (650+ ürünü listelememek için).
List<Product> searchProducts(
  Iterable<Product> products,
  String query, {
  int limit = 30,
}) {
  final normalized = normalizeProductSearch(query.trim());
  if (normalized.isEmpty) return const [];
  final firstToken = normalized.split(RegExp(r'\s+')).first;

  int rank(Product product) {
    final code = normalizeProductSearch(product.presentationCode);
    if (code == normalized) return 0;
    if (code.startsWith(firstToken)) return 1;
    if (code.contains(firstToken)) return 2;
    if (normalizeProductSearch(product.catalogHeadline).contains(firstToken)) {
      return 3;
    }
    return 4;
  }

  final matches =
      products.where((product) => matchesProductSearch(product, query)).toList()
        ..sort((a, b) {
          final byRank = rank(a).compareTo(rank(b));
          if (byRank != 0) return byRank;
          return normalizeProductSearch(
            a.selectionLabel,
          ).compareTo(normalizeProductSearch(b.selectionLabel));
        });
  return matches.take(limit).toList();
}
