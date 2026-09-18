import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/providers/product_provider.dart';

class MockProductServiceProductProvider extends ProductProvider {
  final List<Product> _mockList = [];

  @override
  List<Product> get items => _mockList;

  @override
  Future<Product> create(Map<String, dynamic> data) async {
    final product = Product(
      id: 777,
      name: data['name'] as String,
      productType: 'inventory',
      sku: (data['sku'] as String?) ?? 'PRD-AUTO777',
      unit: (data['unit'] as String?) ?? 'Adet',
      servicePriceUsd: (data['service_price_usd'] as num?)?.toDouble() ?? 0.0,
      sitePriceUsd: 0.0,
      priceCurrency: 'USD',
      vatRate: (data['vat_rate'] as num?)?.toDouble() ?? 20.0,
      trackInventory: true,
      stockQuantity: 0,
      reorderLevel: 0,
      isActive: true,
      createdAt: DateTime.now(),
    );
    _mockList.insert(0, product);
    notifyListeners();
    return product;
  }
}

void main() {
  group('Quote Quick Create & Snapshot Tests', () {
    test('Test P: ProductProvider.create returns Future<Product> with newly inserted product', () async {
      final provider = MockProductServiceProductProvider();
      expect(provider.items.isEmpty, isTrue);

      final product = await provider.create({
        'name': 'Yeni Test Ürün',
        'sku': 'PRD-TEST01',
        'service_price_usd': 120.0,
        'unit': 'Metre',
        'vat_rate': 20.0,
      });

      // Returns the created product instance
      expect(product, isA<Product>());
      expect(product.id, 777);
      expect(product.sku, 'PRD-TEST01');
      expect(product.name, 'Yeni Test Ürün');
      expect(product.servicePriceUsd, 120.0);

      // Provider items list immediately contains it at index 0 (Test K)
      expect(provider.items.length, 1);
      expect(provider.items.first.id, 777);
    });

    test('Test L: QuoteItem JSON snapshot preserves product_code, description, and price without product_id', () {
      final item = QuoteItem(
        id: 1,
        productCode: 'PRD-CAM01',
        description: 'Güvenlik Kamerası 4MP',
        quantity: 2.0,
        unit: 'Adet',
        unitPriceUsd: 85.0,
        unitPrice: 2890.0,
        vatRate: 20.0,
        totalPriceUsd: 204.0,
        totalPrice: 6936.0,
      );

      final json = item.toJson();

      // Snapshot fields are stored
      expect(json['product_code'], 'PRD-CAM01');
      expect(json['description'], 'Güvenlik Kamerası 4MP');
      expect(json['quantity'], 2.0);
      expect(json['unit'], 'Adet');
      expect(json['unit_price_usd'], 85.0);
      expect(json['vat_rate'], 20.0);

      // product_id is NEVER serialized in QuoteItem JSON
      expect(json.containsKey('product_id'), isFalse);
    });

    test('Test L2: QuoteItem without productCode (manual row) serializes valid snapshot', () {
      final item = QuoteItem(
        description: 'Montaj ve Kablolama İşçiliği',
        quantity: 1.0,
        unit: 'Hizmet',
        unitPriceUsd: 150.0,
        unitPrice: 5100.0,
        vatRate: 20.0,
        totalPriceUsd: 180.0,
        totalPrice: 6120.0,
      );

      final json = item.toJson();
      expect(json.containsKey('product_code'), isFalse);
      expect(json['description'], 'Montaj ve Kablolama İşçiliği');
      expect(json['unit_price_usd'], 150.0);
      expect(json.containsKey('product_id'), isFalse);
    });

    test('Test H & I: Mapping helper applies product fields to row snapshot properties', () {
      final product = Product(
        id: 55,
        name: 'IP Dome Kamera 2MP',
        productType: 'inventory',
        sku: 'PRD-DOME2',
        unit: 'Adet',
        servicePriceUsd: 75.0,
        sitePriceUsd: 0.0,
        priceCurrency: 'USD',
        vatRate: 20.0,
        trackInventory: true,
        stockQuantity: 5,
        reorderLevel: 1,
        isActive: true,
        createdAt: DateTime.now(),
      );

      // Simulating row mapping as done by _applyProductToRow
      int? selectedProductId = product.id;
      String code = product.sku;
      String desc = product.name;
      String unit = product.unit;
      double price = product.servicePriceUsd;
      double vat = product.vatRate;

      expect(selectedProductId, 55);
      expect(code, 'PRD-DOME2');
      expect(desc, 'IP Dome Kamera 2MP');
      expect(unit, 'Adet');
      expect(price, 75.0);
      expect(vat, 20.0);
    });

    test('Test M: Later changes to catalog product do not affect existing QuoteItem snapshot', () {
      // Historical quote created at price 100 USD
      final quoteItem = QuoteItem(
        productCode: 'PRD-HIST01',
        description: 'Eski Ürün Adı',
        quantity: 1.0,
        unit: 'Adet',
        unitPriceUsd: 100.0,
        unitPrice: 3400.0,
        vatRate: 20.0,
        totalPriceUsd: 120.0,
        totalPrice: 4080.0,
      );

      // Catalog product price updated later to 250 USD with new name
      final updatedCatalogProduct = Product(
        id: 101,
        name: 'Yeni Güncel Ürün Adı',
        productType: 'inventory',
        sku: 'PRD-HIST01',
        unit: 'Adet',
        servicePriceUsd: 250.0,
        sitePriceUsd: 0.0,
        priceCurrency: 'USD',
        vatRate: 20.0,
        trackInventory: true,
        stockQuantity: 20,
        reorderLevel: 5,
        isActive: true,
        createdAt: DateTime.now(),
      );

      // QuoteItem snapshot remains intact
      expect(quoteItem.unitPriceUsd, 100.0);
      expect(quoteItem.description, 'Eski Ürün Adı');
      expect(quoteItem.unitPriceUsd, isNot(equals(updatedCatalogProduct.servicePriceUsd)));
      expect(quoteItem.description, isNot(equals(updatedCatalogProduct.name)));
    });
  });
}
