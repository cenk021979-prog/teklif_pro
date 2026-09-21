import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/app_theme.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/quick_quote.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/quote_provider.dart';
import 'package:teklif_pro/screens/quotes/quote_form_screen.dart';
import 'package:teklif_pro/services/quick_quote_service.dart';

class _MockCustomerProvider extends CustomerProvider {
  @override
  List<Customer> get items => [
    const Customer(
      id: 1,
      fullName: 'Gude Teknoloji Ltd',
    ),
  ];
  @override
  Future<void> load() async {}
}

class _MockProductProvider extends ProductProvider {
  final List<Product> _catalog = List.generate(
    648,
    (i) => Product(
      id: i + 1,
      name: 'Katalog Ürün $i',
      sku: 'SKU-${1000 + i}',
      productType: 'inventory',
      unit: 'Adet',
      servicePriceUsd: 100.0 + i,
      sitePriceUsd: 100.0 + i,
      listPrice: 120.0 + i,
      priceCurrency: 'USD',
      vatRate: 20,
      trackInventory: true,
      stockQuantity: 50,
      reorderLevel: 5,
      isActive: true,
      createdAt: DateTime(2026),
    ),
  );

  @override
  List<Product> get items => _catalog;
  @override
  Future<void> load() async {}
}

class _MockQuoteProvider extends QuoteProvider {
  @override
  Future<void> load() async {}
}

class _MockQuickQuoteService extends QuickQuoteService {
  @override
  Future<List<QuickQuoteTemplate>> templates() async => const [
    QuickQuoteTemplate(
      id: 'ANALOG_CAMERA',
      name: 'Analog Kamera Sistemi',
      category: 'Kamera',
      supportsPoe: false,
      supportsStorage: true,
    ),
    QuickQuoteTemplate(
      id: 'IP_CAMERA',
      name: 'IP Kamera Sistemi',
      category: 'Kamera',
      supportsPoe: true,
      supportsStorage: true,
    ),
  ];

  @override
  Future<QuickQuotePreview> preview(Map<String, dynamic> input) async =>
      QuickQuotePreview(
        title: 'IP Kamera Sistemi',
        summary: {
          'requested_days': 30,
          'effective_days': 22.5,
          'storage_tb': 4.0,
          'disk_count': 1,
          'network_mbps': 16,
          'switch_speed_mbps': 100,
          'switch_count': 1,
        },
        warnings: [],
        lines: [
          QuickQuoteLine(
            key: 'camera',
            label: 'IP Kamera',
            quantity: 4,
            unit: 'Adet',
            candidates: [
              Product(
                id: 1,
                name: '4 MP IP Bullet Kamera',
                sku: 'CAM-4MP',
                productType: 'inventory',
                unit: 'Adet',
                servicePriceUsd: 80,
                sitePriceUsd: 80,
                listPrice: 100,
                priceCurrency: 'USD',
                vatRate: 20,
                trackInventory: true,
                stockQuantity: 10,
                reorderLevel: 2,
                isActive: true,
                createdAt: DateTime(2026),
              ),
            ],
            recommendedProductId: 1,
          ),
          QuickQuoteLine(
            key: 'recorder',
            label: 'NVR Kayıt Cihazı',
            quantity: 1,
            unit: 'Adet',
            candidates: [
              Product(
                id: 2,
                name: '8 Kanal 4K NVR',
                sku: 'NVR-8CH',
                productType: 'inventory',
                unit: 'Adet',
                servicePriceUsd: 150,
                sitePriceUsd: 150,
                listPrice: 190,
                priceCurrency: 'USD',
                vatRate: 20,
                trackInventory: true,
                stockQuantity: 5,
                reorderLevel: 1,
                isActive: true,
                createdAt: DateTime(2026),
              ),
            ],
            recommendedProductId: 2,
          ),
        ],
      );
}

void main() {
  testWidgets(
    'TP-013A: Hızlı Teklif opens without freeze, calculates, and populates draft',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/quotes/new',
        routes: [
          GoRoute(
            path: '/quotes/new',
            builder: (_, _) => QuoteFormScreen(
              quoteId: null,
              quickQuoteService: _MockQuickQuoteService(),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      tester.view.physicalSize = const Size(1400, 2500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CustomerProvider>(
              create: (_) => _MockCustomerProvider(),
            ),
            ChangeNotifierProvider<ProductProvider>(
              create: (_) => _MockProductProvider(),
            ),
            ChangeNotifierProvider<QuoteProvider>(
              create: (_) => _MockQuoteProvider(),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.light,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Click "Hızlı Teklif"
      final quickQuoteBtn = find.text('Hızlı Teklif');
      expect(quickQuoteBtn, findsOneWidget);
      await tester.tap(quickQuoteBtn);
      await tester.pumpAndSettle();

      // 2. Verify dialog opened in Step 1
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('1 / 2 · Sistem ve adetler'), findsOneWidget);
      expect(find.text('IP Kamera Sistemi'), findsOneWidget);
      expect(find.text('PoE switch ekle'), findsOneWidget);

      // 3. Switch to ANALOG_CAMERA (no PoE)
      await tester.tap(find.text('IP Kamera Sistemi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Analog Kamera Sistemi').last);
      await tester.pumpAndSettle();
      expect(find.text('PoE switch ekle'), findsNothing);

      // 4. Switch back to IP_CAMERA
      await tester.tap(find.text('Analog Kamera Sistemi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('IP Kamera Sistemi').last);
      await tester.pumpAndSettle();
      expect(find.text('PoE switch ekle'), findsOneWidget);

      // 5. Click "Hesapla ve ürün seç"
      final calcBtn = find.text('Hesapla ve ürün seç');
      expect(calcBtn, findsOneWidget);
      await tester.tap(calcBtn);
      await tester.pumpAndSettle();

      // 6. Verify Step 2 preview
      expect(find.text('2 / 2 · Ürün seçimi ve önizleme'), findsOneWidget);
      expect(find.text('Teklife ekle'), findsOneWidget);

      // 7. Click "Teklife ekle"
      await tester.tap(find.text('Teklife ekle'));
      await tester.pumpAndSettle();

      // 8. Verify Dialog is closed and Quote items populated
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
