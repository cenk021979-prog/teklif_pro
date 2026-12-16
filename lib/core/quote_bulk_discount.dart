import '../models/product.dart';

/// Serbest kalemler ve hizmet bedelleri yalnız satırdan düzenlenir.
final _manual = RegExp(
  r'(?:^|[^a-z])(?:iscili[kğ]|montaj|devreye alma|kurulum|nakliye|ulasim|tasima|kargo|hizmet|servis|yazilim|abonelik|lisans|bulut|egitim|bakim|labor|software|licen[cs]e|shipping|freight|service|installation)',
);

bool allowBulkDiscount(Product? product, String line) {
  if (product == null ||
      product.productType != 'inventory' ||
      !product.trackInventory) {
    return false;
  }
  final words = [
    product.sku,
    product.name,
    product.category,
    product.subCategory,
    line,
  ].join(' ').toLowerCase();
  return !_manual.hasMatch(
    words.replaceAll('ı', 'i')
        .replaceAll('ş', 's')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .replaceAll('\u0307', ''),
  );
}
