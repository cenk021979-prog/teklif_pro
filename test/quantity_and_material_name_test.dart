import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/core/quantity_format.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/visit.dart';

/// TP-019E: ortak miktar biçimi ve servis malzeme adının temizliği.
void main() {
  group('formatQuantity', () {
    test('tam sayı ondalıksız, kesir Türkçe virgülle', () {
      expect(formatQuantity(1.0), '1');
      expect(formatQuantity(2.00), '2');
      expect(formatQuantity(1.50), '1,5');
      expect(formatQuantity(2.25), '2,25');
      expect(formatQuantity(1250), '1.250');
    });

    test('birim korunur', () {
      expect(formatQuantity(1.5, unit: 'm'), '1,5 m');
      expect(formatQuantity(2.25, unit: 'kg'), '2,25 kg');
      expect(formatQuantity(2, unit: ' Adet '), '2 Adet');
      expect(formatQuantity(3, unit: ''), '3');
    });

    test('form alanı biçimi ayraçsız ve geri ayrıştırılabilir', () {
      expect(formatQuantityInput(1.0), '1');
      expect(formatQuantityInput(1234.5), '1234,5');
      expect(
        double.parse(formatQuantityInput(2.25).replaceAll(',', '.')),
        2.25,
      );
    });
  });

  Product product({String? brand, String? displayName, required String sku}) =>
      Product(
        id: 7,
        name: displayName ?? sku,
        displayName: displayName,
        sku: sku,
        brand: brand,
        productType: 'inventory',
        unit: 'Adet',
        servicePriceUsd: 1,
        sitePriceUsd: 1,
        priceCurrency: 'USD',
        vatRate: 20,
        trackInventory: false,
        stockQuantity: 0,
        reorderLevel: 0,
        isActive: true,
        createdAt: DateTime(2026),
      );

  group('servis malzeme adı', () {
    test('kısa ad "Marka Kısa Ad"; dahili SKU yok', () {
      final p = product(
        brand: 'Hikvision',
        displayName: 'PoE Switch 4+2',
        sku: 'v075|genel|poe-switch-4p2|e662c9a1b2',
      );
      expect(p.shortLabel, 'Hikvision PoE Switch 4+2');
      expect(p.shortLabel.contains('|'), isFalse);
      expect(Product.cleanCode(p.sku).contains('|'), isFalse);
      expect(Product.cleanCode(p.sku).contains('e662c'), isFalse);
    });

    test('eski kayıttaki dahili SKU müşteri fiyatlamasına sızmaz', () {
      final visit = ServiceVisit(
        id: 1,
        customerId: 1,
        scheduledDate: DateTime(2026, 9, 30),
        status: 'completed',
        laborAmountUsd: 0,
        laborAmount: 0,
        vatRate: 0,
        materialTotalUsd: 10,
        materialTotal: 400,
        vatTotalUsd: 0,
        vatTotal: 0,
        grandTotalUsd: 10,
        grandTotal: 400,
        exchangeRate: 40,
        createdAt: DateTime(2026, 9, 30),
        items: const [
          ServiceVisitItem(
            productCode: 'v075|genel|poe-switch-4p2|e662c9a1b2',
            materialName: 'v075|genel|poe-switch-4p2|e662c9a1b2',
            quantity: 1.5,
            unitPriceUsd: 10,
            unitPrice: 400,
            totalPriceUsd: 15,
            totalPrice: 600,
          ),
        ],
      );
      final item = visit.customerPricing.items.single;
      expect(item.materialName.contains('|'), isFalse);
      expect(item.materialName.contains('e662c'), isFalse);
      expect(item.materialName, isNotEmpty);
      expect(item.formattedQuantity, '1,5');
    });
  });
}
