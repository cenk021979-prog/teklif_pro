import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/widgets/products/quick_product_create_dialog.dart';

class FakeProductProvider extends ProductProvider {
  final List<Product> _mockItems;
  Map<String, dynamic>? lastCreatedPayload;
  Object? errorToThrow;
  Product? productToReturn;

  FakeProductProvider({List<Product>? initialItems})
      : _mockItems = initialItems != null ? List.from(initialItems) : [];

  @override
  List<Product> get items => _mockItems;

  @override
  Future<Product> create(Map<String, dynamic> data) async {
    lastCreatedPayload = data;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    final created = productToReturn ??
        Product(
          id: 999,
          name: data['name'] as String,
          productType: 'inventory',
          sku: (data['sku'] as String?) ?? 'PRD-AUTOSKU1',
          unit: (data['unit'] as String?) ?? 'Adet',
          servicePriceUsd:
              (data['service_price_usd'] as num?)?.toDouble() ?? 0.0,
          sitePriceUsd: 0.0,
          priceCurrency: 'USD',
          vatRate: (data['vat_rate'] as num?)?.toDouble() ?? 20.0,
          trackInventory: true,
          stockQuantity: 0,
          reorderLevel: 0,
          isActive: true,
          createdAt: DateTime.now(),
        );
    _mockItems.insert(0, created);
    notifyListeners();
    return created;
  }
}

Widget createTestApp({
  required Widget child,
  required ProductProvider productProvider,
}) {
  return ChangeNotifierProvider<ProductProvider>.value(
    value: productProvider,
    child: MaterialApp(
      home: Scaffold(body: child),
    ),
  );
}

Product _makeProduct({
  int id = 1,
  String name = 'Test Ürün',
  String sku = 'PRD-0001',
  String? brand,
}) {
  return Product(
    id: id,
    name: name,
    productType: 'inventory',
    sku: sku,
    brand: brand,
    unit: 'Adet',
    servicePriceUsd: 100.0,
    sitePriceUsd: 0.0,
    priceCurrency: 'USD',
    vatRate: 20.0,
    trackInventory: true,
    stockQuantity: 10,
    reorderLevel: 2,
    isActive: true,
    createdAt: DateTime.now(),
  );
}

void main() {
  group('QuickProductCreateDialog Tests', () {
    testWidgets(
      'Test C: Quick dialog pre-fills initial values from row',
      (tester) async {
        final provider = FakeProductProvider();
        await tester.pumpWidget(
          createTestApp(
            productProvider: provider,
            child: const QuickProductCreateDialog(
              initialName: 'Kablo Kanalı 40x40',
              initialPrice: 15.5,
              initialUnit: 'Metre',
              initialVatRate: 10.0,
            ),
          ),
        );

        expect(find.text('Kablo Kanalı 40x40'), findsOneWidget);
        expect(find.text('15.5'), findsOneWidget);
        expect(find.text('Metre'), findsOneWidget);
        expect(find.text('10'), findsOneWidget);
      },
    );

    testWidgets(
      'Test D: When SKU is empty, payload does not contain sku and excluded fields',
      (tester) async {
        final provider = FakeProductProvider();
        await tester.pumpWidget(
          createTestApp(
            productProvider: provider,
            child: const QuickProductCreateDialog(
              initialName: 'Otomatik SKU Testi',
              initialPrice: 50.0,
            ),
          ),
        );

        await tester.tap(find.text('Ürünü Kaydet'));
        await tester.pumpAndSettle();

        expect(provider.lastCreatedPayload, isNotNull);
        final payload = provider.lastCreatedPayload!;
        expect(payload['name'], 'Otomatik SKU Testi');
        expect(payload.containsKey('sku'), isFalse);
        expect(payload['service_price_usd'], 50.0);
        // Excluded fields must not be present
        expect(payload.containsKey('site_price_usd'), isFalse);
        expect(payload.containsKey('list_price'), isFalse);
        expect(payload.containsKey('barcode'), isFalse);
        expect(payload.containsKey('legacy_key'), isFalse);
        expect(payload.containsKey('track_inventory'), isFalse);
        expect(payload.containsKey('stock_quantity'), isFalse);
        expect(payload.containsKey('is_active'), isFalse);
      },
    );

    testWidgets(
      'Test E: Manual SKU is included in payload',
      (tester) async {
        final provider = FakeProductProvider();
        await tester.pumpWidget(
          createTestApp(
            productProvider: provider,
            child: const QuickProductCreateDialog(
              initialName: 'Manuel SKU Testi',
            ),
          ),
        );

        await tester.enterText(
          find.widgetWithText(TextFormField, 'SKU / Ürün Kodu (Opsiyonel)'),
          'MANUAL-SKU-99',
        );
        await tester.tap(find.text('Ürünü Kaydet'));
        await tester.pumpAndSettle();

        expect(provider.lastCreatedPayload?['sku'], 'MANUAL-SKU-99');
      },
    );

    testWidgets(
      'Test F: HTTP 409 conflict displays error banner without closing dialog',
      (tester) async {
        final provider = FakeProductProvider();
        provider.errorToThrow = DioException(
          requestOptions: RequestOptions(path: '/products/'),
          response: Response(
            requestOptions: RequestOptions(path: '/products/'),
            statusCode: 409,
            data: {'detail': "SKU 'DUP-SKU' zaten kullanımda."},
          ),
        );

        await tester.pumpWidget(
          createTestApp(
            productProvider: provider,
            child: const QuickProductCreateDialog(
              initialName: 'Çakışan Ürün',
            ),
          ),
        );

        await tester.tap(find.text('Ürünü Kaydet'));
        await tester.pumpAndSettle();

        // Dialog must remain open and display the detail message
        expect(find.text("SKU 'DUP-SKU' zaten kullanımda."), findsOneWidget);
        expect(find.byType(QuickProductCreateDialog), findsOneWidget);
        // Form field data preserved
        expect(find.text('Çakışan Ürün'), findsOneWidget);
      },
    );

    testWidgets(
      'Test G: Dialog cancel pops null without calling create',
      (tester) async {
        final provider = FakeProductProvider();
        Product? poppedResult = _makeProduct();

        await tester.pumpWidget(
          ChangeNotifierProvider<ProductProvider>.value(
            value: provider,
            child: MaterialApp(
              home: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () async {
                      poppedResult = await showQuickProductCreateDialog(
                        context,
                        initialName: 'İptal Edilecek',
                      );
                    },
                    child: const Text('Aç'),
                  );
                },
              ),
            ),
          ),
        );

        await tester.tap(find.text('Aç'));
        await tester.pumpAndSettle();

        expect(find.byType(QuickProductCreateDialog), findsOneWidget);
        await tester.tap(find.text('İptal'));
        await tester.pumpAndSettle();

        expect(find.byType(QuickProductCreateDialog), findsNothing);
        expect(poppedResult, isNull);
        expect(provider.lastCreatedPayload, isNull);
      },
    );

    testWidgets(
      'Test M: Exact normalized duplicate detection (trim + lowercase) shows warning',
      (tester) async {
        final existing = _makeProduct(name: 'IP Bullet Kamera', sku: 'CAM-001');
        final provider = FakeProductProvider(initialItems: [existing]);

        await tester.pumpWidget(
          createTestApp(
            productProvider: provider,
            child: const QuickProductCreateDialog(),
          ),
        );

        // Enter exact name with different casing and leading/trailing whitespace
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Ürün / Hizmet Adı *'),
          '   ip bullet kamera   ',
        );
        await tester.pump();

        expect(find.text('Kayıtlı benzer ürün bulundu'), findsOneWidget);
        expect(find.text('Mevcut Ürünü Kullan'), findsOneWidget);
      },
    );

    testWidgets(
      'Test N: Duplicate warning allows user to continue creating new product',
      (tester) async {
        final existing = _makeProduct(name: 'Switch 8 Port', sku: 'SW-008');
        final provider = FakeProductProvider(initialItems: [existing]);

        await tester.pumpWidget(
          createTestApp(
            productProvider: provider,
            child: const QuickProductCreateDialog(
              initialName: 'switch 8 port',
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Kayıtlı benzer ürün bulundu'), findsOneWidget);
        expect(find.text('Yine de Yeni Oluştur'), findsOneWidget);

        await tester.ensureVisible(find.text('Yine de Yeni Oluştur'));
        await tester.tap(find.text('Yine de Yeni Oluştur'));
        await tester.pumpAndSettle();

        expect(provider.lastCreatedPayload, isNotNull);
        expect(provider.lastCreatedPayload?['name'], 'switch 8 port');
      },
    );

    testWidgets(
      'Test O: "Mevcut Ürünü Kullan" returns existing product without calling create',
      (tester) async {
        final existing = _makeProduct(name: 'UPS 1000VA', sku: 'UPS-001');
        final provider = FakeProductProvider(initialItems: [existing]);
        Product? poppedResult;

        await tester.pumpWidget(
          ChangeNotifierProvider<ProductProvider>.value(
            value: provider,
            child: MaterialApp(
              home: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () async {
                      poppedResult = await showQuickProductCreateDialog(
                        context,
                        initialName: 'ups 1000va',
                      );
                    },
                    child: const Text('Aç'),
                  );
                },
              ),
            ),
          ),
        );

        await tester.tap(find.text('Aç'));
        await tester.pumpAndSettle();

        expect(find.text('Kayıtlı benzer ürün bulundu'), findsOneWidget);
        await tester.tap(find.text('Mevcut Ürünü Kullan'));
        await tester.pumpAndSettle();

        expect(find.byType(QuickProductCreateDialog), findsNothing);
        expect(poppedResult?.id, existing.id);
        expect(poppedResult?.sku, existing.sku);
        // NO API POST
        expect(provider.lastCreatedPayload, isNull);
      },
    );
  });
}
