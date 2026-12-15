import '../models/product.dart';

/// A quote may contain a raw SKU or the model code shown by the picker.
/// A repeated SKU in the quote remains independently selectable per line.
Map<int, Product> matchQuoteProducts(
  List<String?> codes,
  Iterable<Product> products,
) {
  String key(String? value) => value?.trim().toUpperCase() ?? '';
  final wanted = codes.map(key).toSet()..remove('');
  final bySku = <String, Product?>{};
  final byModel = <String, Product?>{};
  void add(Map<String, Product?> map, String code, Product product) {
    if (!wanted.contains(code)) return;
    if (map.containsKey(code) && map[code]?.id != product.id) {
      map[code] = null; // Ambiguous identity. Never borrow a different image.
    } else {
      map[code] = product;
    }
  }

  for (final product in products) {
    add(bySku, key(product.sku), product);
    add(byModel, key(product.presentationCode), product);
  }
  final result = <int, Product>{};
  for (var i = 0; i < codes.length; i++) {
    final code = key(codes[i]);
    final product = bySku.containsKey(code) ? bySku[code] : byModel[code];
    if (product != null) result[i] = product;
  }
  return result;
}
