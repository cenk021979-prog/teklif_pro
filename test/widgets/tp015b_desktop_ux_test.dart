import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/app_theme.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/exchange_rate_snapshot.dart';
import 'package:teklif_pro/models/invoice.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/quick_quote.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/models/service_request.dart';
import 'package:teklif_pro/models/visit.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/invoice_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/quote_provider.dart';
import 'package:teklif_pro/providers/service_request_provider.dart';
import 'package:teklif_pro/providers/visit_provider.dart';
import 'package:teklif_pro/screens/dashboard/dashboard_screen.dart';
import 'package:teklif_pro/screens/quotes/quote_detail_screen.dart';
import 'package:teklif_pro/screens/quotes/quote_form_screen.dart';
import 'package:teklif_pro/screens/quotes/widgets/quick_quote_dialog.dart';
import 'package:teklif_pro/screens/visits/visit_form_screen.dart';
import 'package:teklif_pro/services/quick_quote_service.dart';
import 'package:teklif_pro/services/quote_document_service.dart';

class _StubCustomerProvider extends CustomerProvider {
  final List<Customer> _customers;
  _StubCustomerProvider([List<Customer>? customers])
    : _customers =
          customers ??
          const [
            Customer(
              id: 1,
              customerCode: 'MUS-001',
              fullName: 'Gude Teknoloji Ltd',
            ),
          ];

  @override
  List<Customer> get items => _customers;

  @override
  Future<void> load() async {}
}

class _StubProductProvider extends ProductProvider {
  final List<Product> _products;
  _StubProductProvider(this._products);

  @override
  List<Product> get items => _products;

  @override
  Future<void> load() async {}
}

class _StubQuoteProvider extends QuoteProvider {
  final List<Quote> _stubItems;
  Map<String, dynamic>? lastCreatedData;
  int? lastUpdatedId;
  Map<String, dynamic>? lastUpdatedData;

  _StubQuoteProvider([List<Quote>? initial]) : _stubItems = [...?initial];

  @override
  List<Quote> get items => _stubItems;

  @override
  Future<void> load() async {}

  @override
  Future<Quote?> create(Map<String, dynamic> data) async {
    lastCreatedData = Map<String, dynamic>.from(data);
    final created = Quote(
      id: 777,
      customerId: (data['customer_id'] as int?) ?? 1,
      quoteCode: 'TEK-777',
      title: (data['title'] as String?) ?? 'Yeni Teklif',
      customerCompanyName: data['customer_company_name'] as String?,
      subtotalUsd: 100,
      subtotal: 3800,
      vatTotalUsd: 20,
      vatTotal: 760,
      totalAmountUsd: 120,
      totalAmount: 4560,
      exchangeRate: ((data['exchange_rate'] as num?) ?? 38).toDouble(),
      status: (data['status'] as String?) ?? 'draft',
      pricesIncludeVat: data['prices_include_vat'] == true,
      showVat: data['show_vat'] != false,
      createdAt: DateTime(2026, 3, 24),
      items: const [
        QuoteItem(
          productCode: 'DS-2CD2T43G2-2I',
          description: '4 MP AcuSense Bullet Kamera',
          quantity: 1,
          unit: 'Adet',
          unitPriceUsd: 100,
          unitPrice: 3800,
          vatRate: 20,
          totalPriceUsd: 120,
          totalPrice: 4560,
        ),
      ],
    );
    _stubItems.insert(0, created);
    notifyListeners();
    return null;
  }

  @override
  Future<Quote?> update(int id, Map<String, dynamic> data) async {
    lastUpdatedId = id;
    lastUpdatedData = Map<String, dynamic>.from(data);
    final idx = _stubItems.indexWhere((q) => q.id == id);
    final updated = Quote(
      id: id,
      customerId: (data['customer_id'] as int?) ?? 1,
      quoteCode: 'TEK-$id',
      title: (data['title'] as String?) ?? 'Güncel Teklif',
      customerCompanyName: data['customer_company_name'] as String?,
      subtotalUsd: 100,
      subtotal: 3800,
      vatTotalUsd: 20,
      vatTotal: 760,
      totalAmountUsd: 120,
      totalAmount: 4560,
      exchangeRate: ((data['exchange_rate'] as num?) ?? 38).toDouble(),
      status: (data['status'] as String?) ?? 'draft',
      pricesIncludeVat: data['prices_include_vat'] == true,
      showVat: data['show_vat'] != false,
      createdAt: DateTime(2026, 3, 24),
      items: const [
        QuoteItem(
          productCode: 'DS-2CD2T43G2-2I',
          description: '4 MP AcuSense Bullet Kamera',
          quantity: 1,
          unit: 'Adet',
          unitPriceUsd: 100,
          unitPrice: 3800,
          vatRate: 20,
          totalPriceUsd: 120,
          totalPrice: 4560,
        ),
      ],
    );
    if (idx != -1) {
      _stubItems[idx] = updated;
    } else {
      _stubItems.add(updated);
    }
    notifyListeners();
    return null;
  }
}

class _StubServiceRequestProvider extends ServiceRequestProvider {
  @override
  List<ServiceRequest> get items => const [];

  @override
  Future<void> load() async {}
}

class _StubVisitProvider extends VisitProvider {
  @override
  List<ServiceVisit> get items => const [];

  @override
  Future<void> load() async {}
}

class _StubInvoiceProvider extends InvoiceProvider {
  @override
  List<Invoice> get items => const [];

  @override
  Future<void> load() async {}
}

class _AlignmentQuickQuoteService extends QuickQuoteService {
  final List<Product> cameraCandidates;
  final List<Product> cableCandidates;

  _AlignmentQuickQuoteService({
    required this.cameraCandidates,
    required this.cableCandidates,
  });

  @override
  Future<List<QuickQuoteTemplate>> templates() async => const [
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
        summary: const {
          'requested_days': 15,
          'effective_days': 15,
          'storage_tb': 1.2,
          'disk_count': 1,
          'network_mbps': 8,
          'switch_speed_mbps': 100,
          'switch_count': 1,
        },
        warnings: const [],
        lines: [
          QuickQuoteLine(
            key: 'camera',
            label: 'IP Kamera',
            quantity: 4,
            unit: 'Adet',
            candidates: cameraCandidates,
            recommendedProductId: cameraCandidates.first.id,
          ),
          QuickQuoteLine(
            key: 'cable',
            label: 'CAT6 Kablo',
            quantity: 100,
            unit: 'Metre',
            candidates: cableCandidates,
            recommendedProductId: cableCandidates.first.id,
          ),
        ],
      );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
    await initializeDateFormatting('tr_TR');
    await Storage.saveLastUsdTry(
      jsonEncode(
        ExchangeRateSnapshot(
          baseCurrency: 'USD',
          quoteCurrency: 'TRY',
          rate: 38.0,
          rateDate: DateTime(2026, 3, 24),
          source: 'TCMB',
        ).toJson(),
      ),
    );
  });

  group('TP-015B Desktop UX & Acceptance Tests', () {
    testWidgets(
      'TP-019B panel: eylemler üstte, son teklifler ortada, canlı sayılar altta',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        String currentLocation = '/';
        GoRoute page(String path) => GoRoute(
          path: path,
          builder: (_, _) {
            currentLocation = path;
            return Scaffold(body: Text('PAGE $path'));
          },
        );
        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(path: '/', builder: (_, _) => const DashboardScreen()),
            page('/products'),
            page('/customers'),
            page('/quotes'),
            page('/quotes/new'),
            page('/visits/new'),
            page('/customers/new'),
            page('/products/new'),
            GoRoute(
              path: '/quotes/:id',
              builder: (_, s) {
                currentLocation = '/quotes/${s.pathParameters['id']}';
                return const Scaffold(body: Text('PAGE_QUOTE_DETAIL'));
              },
            ),
          ],
        );
        addTearDown(router.dispose);

        final auth = AuthProvider();
        addTearDown(auth.dispose);
        Product product(int id) => Product(
          id: id,
          name: 'Ürün $id',
          sku: 'SKU-$id',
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
        final quote = Quote(
          id: 42,
          customerId: 1,
          quoteCode: 'TK-042',
          title: 'Kamera Sistemi',
          customerCompanyName: 'Anka Yapı',
          subtotalUsd: 0,
          subtotal: 0,
          vatTotalUsd: 0,
          vatTotal: 0,
          totalAmountUsd: 0,
          totalAmount: 0,
          status: 'sent',
          pricesIncludeVat: false,
          createdAt: DateTime(2026, 9, 29),
          items: const [],
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AuthProvider>.value(value: auth),
              ChangeNotifierProvider<CustomerProvider>(
                create: (_) => _StubCustomerProvider(),
              ),
              ChangeNotifierProvider<ProductProvider>(
                create: (_) =>
                    _StubProductProvider([product(1), product(2), product(3)]),
              ),
              ChangeNotifierProvider<ServiceRequestProvider>(
                create: (_) => _StubServiceRequestProvider(),
              ),
              ChangeNotifierProvider<QuoteProvider>(
                create: (_) => _StubQuoteProvider([quote]),
              ),
              ChangeNotifierProvider<VisitProvider>(
                create: (_) => _StubVisitProvider(),
              ),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: AppTheme.light,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Yarım/boş bölümler ve koda gömülü sayılar yok.
        for (final gone in [
          'Hızlı Eylemler',
          'Finansal Görünüm',
          'Operasyon Özeti',
          'Fatura Kes',
          'Son Servis Talepleri',
        ]) {
          expect(find.text(gone), findsNothing, reason: gone);
        }
        expect(find.textContaining('648'), findsNothing);
        // Servis talebi yokken "Açık Talep" sayacı çizilmez.
        expect(
          find.byKey(const ValueKey('home_stat_service_requests')),
          findsNothing,
        );
        // Ziyaret yokken "Bu Haftaki Servisler" kartı çizilmez.
        expect(find.byKey(const ValueKey('home_active_visits')), findsNothing);

        // Hiyerarşi: eylemler → son teklifler → sayaçlar.
        final quoteAction = find.byKey(const ValueKey('home_action_quote'));
        final recent = find.byKey(const ValueKey('home_recent_quotes'));
        final stats = find.byKey(const ValueKey('home_stat_products'));
        expect(tester.getTopLeft(quoteAction).dy, lessThan(200));
        expect(
          tester.getTopLeft(quoteAction).dy,
          lessThan(tester.getTopLeft(recent).dy),
        );
        expect(
          tester.getTopLeft(recent).dy,
          lessThan(tester.getTopLeft(stats).dy),
        );
        for (final key in [
          'home_action_visit',
          'home_action_customer',
          'home_action_product',
        ]) {
          expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
        }

        // Canlı sayı: stub katalogda 3 aktif ürün.
        expect(
          find.descendant(of: stats, matching: find.text('3')),
          findsOneWidget,
        );
        expect(find.text('Kamera Sistemi'), findsOneWidget);
        expect(find.text('TK-042 · Anka Yapı'), findsOneWidget);

        // Program aç → tek tık → teklif formu.
        await tester.tap(quoteAction);
        await tester.pumpAndSettle();
        expect(currentLocation, '/quotes/new');

        router.go('/');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kamera Sistemi'));
        await tester.pumpAndSettle();
        expect(currentLocation, '/quotes/42');

        for (final (key, route) in [
          ('home_stat_products', '/products'),
          ('home_stat_customers', '/customers'),
          ('home_stat_pending_quotes', '/quotes'),
          ('home_action_visit', '/visits/new'),
        ]) {
          router.go('/');
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(ValueKey(key)));
          await tester.pumpAndSettle();
          expect(currentLocation, route, reason: key);
        }
      },
    );

    testWidgets(
      'Quick Quote aligns columns with fixed image slot on wide desktop and omits empty box on narrow window',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final camWithImg = Product(
          id: 10,
          name: '2 MP Sabit Lensli IR Bullet IP Kamera',
          sku: 'v075|hikvision|ds-2cd1023g2-liuf|abc12345',
          modelCode: 'DS-2CD1023G2-LIUF',
          productType: 'inventory',
          unit: 'Adet',
          servicePriceUsd: 45,
          sitePriceUsd: 45,
          listPrice: 60,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: true,
          stockQuantity: 10,
          reorderLevel: 2,
          isActive: true,
          offerDescription: '2 MP Sabit Lensli IR Bullet IP Kamera',
          imagePath:
              'assets/product_images_v075/Hikvision_DS-2CD1027G2H-LIUF_p1_r12.png',
          createdAt: DateTime(2026),
        );
        final camNoImg = Product(
          id: 11,
          name: '2 MP Dome IP Kamera',
          sku: 'v075|hikvision|ds-2cd1123g2-liuf|def67890',
          modelCode: 'DS-2CD1123G2-LIUF',
          productType: 'inventory',
          unit: 'Adet',
          servicePriceUsd: 42,
          sitePriceUsd: 42,
          listPrice: 55,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: true,
          stockQuantity: 10,
          reorderLevel: 2,
          isActive: true,
          offerDescription: '2 MP Dome IP Kamera',
          imagePath: null,
          createdAt: DateTime(2026),
        );
        final cableNoImg = Product(
          id: 20,
          name: 'CAT6 Bakır Kablo',
          sku: 'CAB-CAT6',
          productType: 'inventory',
          unit: 'Metre',
          servicePriceUsd: 0.5,
          sitePriceUsd: 0.5,
          listPrice: 0.7,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: true,
          stockQuantity: 500,
          reorderLevel: 100,
          isActive: true,
          offerDescription: 'CAT6 Bakır Kablo',
          imagePath: null,
          createdAt: DateTime(2026),
        );

        final service = _AlignmentQuickQuoteService(
          cameraCandidates: [camWithImg, camNoImg],
          cableCandidates: [cableNoImg],
        );

        QuickQuoteDraft? draftResult;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    draftResult = await showQuickQuoteDialog(
                      context,
                      service: service,
                    );
                  },
                  child: const Text('Aç'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Aç'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Hesapla ve ürün seç'));
        await tester.pumpAndSettle();

        // Wide desktop: image slot exists for both rows (with image and without image) with identical width (52)
        final camImageSlot = find.byKey(const ValueKey('image_slot_camera'));
        final cableImageSlot = find.byKey(const ValueKey('image_slot_cable'));
        expect(camImageSlot, findsOneWidget);
        expect(cableImageSlot, findsOneWidget);
        expect(tester.getSize(camImageSlot).width, 52);
        expect(tester.getSize(cableImageSlot).width, 52);

        // Model column starts at exact same horizontal X coordinate for both rows
        final camModelDropdown = find.byKey(const ValueKey('camera_10'));
        final cableModelDropdown = find.byKey(const ValueKey('cable_20'));
        expect(
          tester.getTopLeft(camModelDropdown).dx,
          equals(tester.getTopLeft(cableModelDropdown).dx),
        );

        // Camera row shows thumbnail; cable row has no image widget and no placeholder
        expect(find.byKey(const ValueKey('image_camera_10')), findsOneWidget);
        expect(find.byKey(const ValueKey('image_cable_20')), findsNothing);
        expect(find.text('Ürün görseli bulunmuyor'), findsNothing);

        // Internal v075|... SKU is never shown in dropdown
        expect(find.textContaining('v075|'), findsNothing);

        // Switch camera model to camNoImg -> thumbnail disappears but wide desktop column alignment stays identical
        await tester.tap(find.byKey(const ValueKey('camera_10')));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('DS-2CD1123G2-LIUF').last);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('image_camera_10')), findsNothing);
        expect(find.byKey(const ValueKey('image_camera_11')), findsNothing);
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('camera_11'))).dx,
          equals(tester.getTopLeft(cableModelDropdown).dx),
        );

        // Narrow window (Wrap mode): rows without image do NOT render empty 52x44 image_slot boxes
        tester.view.physicalSize = const Size(520, 900);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('image_slot_camera')), findsNothing);
        expect(find.byKey(const ValueKey('image_slot_cable')), findsNothing);

        // Switch back to wide desktop and apply to quote
        tester.view.physicalSize = const Size(1440, 1000);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Teklife ekle'));
        await tester.pumpAndSettle();

        expect(draftResult, isNotNull);
        final camDraft = draftResult!.items.first;
        expect(camDraft.description, '2 MP Dome IP Kamera');
        expect(camDraft.productCode, 'DS-2CD1123G2-LIUF');
        expect(camDraft.productCode!.contains('v075'), isFalse);
      },
    );

    test(
      'Product selectionLabel and quoteDescription hide internal v075 SKU even under fallback and deduplicate identical lines',
      () {
        final importedProduct = Product(
          id: 50,
          name: '16 Kanal AcuSense DVR',
          sku: 'v075|hikvision|ids-7216hqhi-m2-s|998877',
          modelCode: 'iDS-7216HQHI-M2/S',
          productType: 'inventory',
          unit: 'Adet',
          servicePriceUsd: 180,
          sitePriceUsd: 180,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: true,
          stockQuantity: 5,
          reorderLevel: 1,
          isActive: true,
          offerDescription: '16 Kanal AcuSense DVR\n16 Kanal AcuSense DVR',
          createdAt: DateTime(2026),
        );

        expect(importedProduct.presentationCode, 'iDS-7216HQHI-M2/S');
        expect(importedProduct.selectionLabel.contains('v075'), isFalse);
        expect(
          importedProduct.selectionLabel,
          'iDS-7216HQHI-M2/S · 16 Kanal AcuSense DVR',
        );
        expect(importedProduct.quoteDescription, '16 Kanal AcuSense DVR');

        // Fallback edge case: modelCode is null and both sku and name contain v075|...
        final fallbackProduct = Product(
          id: 51,
          name: 'v075|hikvision|ds-2ce16d0t-irpf|112233',
          sku: 'v075|hikvision|ds-2ce16d0t-irpf|112233',
          modelCode: null,
          productType: 'inventory',
          unit: 'Adet',
          servicePriceUsd: 25,
          sitePriceUsd: 25,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: true,
          stockQuantity: 10,
          reorderLevel: 2,
          isActive: true,
          offerDescription: '2 MP Sabit Lensli HDTVI Bullet Kamera',
          createdAt: DateTime(2026),
        );

        expect(fallbackProduct.presentationCode, 'ds-2ce16d0t-irpf');
        expect(fallbackProduct.selectionLabel.contains('v075'), isFalse);
        expect(
          fallbackProduct.selectionLabel,
          'ds-2ce16d0t-irpf · 2 MP Sabit Lensli HDTVI Bullet Kamera',
        );
        expect(fallbackProduct.quoteDescription.contains('v075'), isFalse);
        expect(
          fallbackProduct.quoteDescription,
          '2 MP Sabit Lensli HDTVI Bullet Kamera',
        );

        final emptyCodeFallback = Product(
          id: 52,
          name: 'v075|hikvision||112233',
          sku: 'v075|hikvision||112233',
          modelCode: null,
          productType: 'inventory',
          unit: 'Adet',
          servicePriceUsd: 25,
          sitePriceUsd: 25,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: true,
          stockQuantity: 10,
          reorderLevel: 2,
          isActive: true,
          offerDescription: 'Saha Montaj Aparatı',
          createdAt: DateTime(2026),
        );
        expect(emptyCodeFallback.presentationCode, '');
        expect(emptyCodeFallback.selectionLabel.contains('v075'), isFalse);
        expect(emptyCodeFallback.selectionLabel, 'Saha Montaj Aparatı');
      },
    );

    testWidgets(
      'VisitFormScreen product selector uses clean selectionLabel without v075 SKU',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final importedProduct = Product(
          id: 60,
          name: '8 Kanal PoE NVR',
          sku: 'v075|hikvision|ds-7608ni-q1-8p|445566',
          modelCode: 'DS-7608NI-Q1/8P',
          productType: 'inventory',
          unit: 'Adet',
          servicePriceUsd: 140,
          sitePriceUsd: 140,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: true,
          stockQuantity: 4,
          reorderLevel: 1,
          isActive: true,
          offerDescription: '8 Kanal PoE NVR',
          createdAt: DateTime(2026),
        );

        final router = GoRouter(
          initialLocation: '/visits/new',
          routes: [
            GoRoute(
              path: '/visits/new',
              builder: (_, _) => const VisitFormScreen(visitId: null),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<CustomerProvider>(
                create: (_) => _StubCustomerProvider(),
              ),
              ChangeNotifierProvider<ProductProvider>(
                create: (_) => _StubProductProvider([importedProduct]),
              ),
              ChangeNotifierProvider<VisitProvider>(
                create: (_) => _StubVisitProvider(),
              ),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: AppTheme.light,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // TP-019C: servis formu da teklifteki aranabilir ürün alanını kullanır.
        final search = find.widgetWithText(TextField, 'Ürün ara');
        await tester.ensureVisible(search);
        await tester.pumpAndSettle();
        await tester.enterText(search, '7608');
        await tester.pumpAndSettle();

        expect(find.textContaining('v075|'), findsNothing);
        expect(find.text('DS-7608NI-Q1/8P'), findsOneWidget);

        await tester.tap(find.text('DS-7608NI-Q1/8P'));
        await tester.pumpAndSettle();
        expect(find.textContaining('v075|'), findsNothing);
        expect(
          find.textContaining('DS-7608NI-Q1/8P · 8 Kanal PoE NVR'),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'QuoteFormScreen validates missing customer with real focus, supports sticky save in create & edit modes, and handles narrow window without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prodWithImage = Product(
          id: 101,
          name: '4 MP AcuSense Bullet Kamera',
          sku: 'v075|hikvision|ds-2cd2t43g2-2i|123456',
          modelCode: 'DS-2CD2T43G2-2I',
          productType: 'inventory',
          unit: 'Adet',
          servicePriceUsd: 80,
          sitePriceUsd: 80,
          listPrice: 100,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: true,
          stockQuantity: 15,
          reorderLevel: 3,
          isActive: true,
          offerDescription: '4 MP AcuSense Bullet Kamera',
          imagePath:
              'assets/product_images_v075/Hikvision_DS-2CD1027G2H-LIUF_p1_r12.png',
          createdAt: DateTime(2026),
        );

        final prodWithoutImage = Product(
          id: 102,
          name: 'Devreye Alma Hizmeti',
          sku: 'SRV-INSTALL',
          productType: 'service',
          unit: 'Hizmet',
          servicePriceUsd: 150,
          sitePriceUsd: 150,
          listPrice: 150,
          priceCurrency: 'USD',
          vatRate: 20,
          trackInventory: false,
          stockQuantity: 0,
          reorderLevel: 0,
          isActive: true,
          offerDescription: 'Devreye Alma Hizmeti',
          imagePath: null,
          createdAt: DateTime(2026),
        );

        final existingQuote = Quote(
          id: 42,
          customerId: 1,
          quoteCode: 'TEK-042',
          title: 'Mevcut Kamera Teklifi',
          customerCompanyName: 'Gude Teknoloji Ltd',
          subtotalUsd: 100,
          subtotal: 3800,
          vatTotalUsd: 20,
          vatTotal: 760,
          totalAmountUsd: 120,
          totalAmount: 4560,
          exchangeRate: 38.0,
          exchangeRateDate: DateTime(2026, 3, 24),
          exchangeRateSource: 'TCMB',
          status: 'draft',
          pricesIncludeVat: false,
          showVat: false,
          createdAt: DateTime(2026, 3, 24),
          items: const [
            QuoteItem(
              productCode: 'DS-2CD2T43G2-2I',
              description: '4 MP AcuSense Bullet Kamera',
              quantity: 1,
              unit: 'Adet',
              priceCurrency: 'USD',
              sourceListPrice: 100,
              sourceUnitPrice: 100,
              unitPriceUsd: 100,
              unitPrice: 3800,
              vatRate: 20,
              totalPriceUsd: 120,
              totalPrice: 4560,
            ),
          ],
        );

        final quoteProvider = _StubQuoteProvider([existingQuote]);
        final router = GoRouter(
          initialLocation: '/quotes/new',
          routes: [
            GoRoute(
              path: '/quotes/new',
              builder: (_, _) => const QuoteFormScreen(quoteId: null),
            ),
            GoRoute(
              path: '/quotes/:id/edit',
              builder: (_, state) => QuoteFormScreen(
                quoteId: int.parse(state.pathParameters['id']!),
              ),
            ),
            GoRoute(
              path: '/quotes',
              builder: (_, _) => const Scaffold(body: Text('QUOTES_LIST')),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<CustomerProvider>(
                create: (_) => _StubCustomerProvider(),
              ),
              ChangeNotifierProvider<ProductProvider>(
                create: (_) =>
                    _StubProductProvider([prodWithImage, prodWithoutImage]),
              ),
              ChangeNotifierProvider<QuoteProvider>.value(value: quoteProvider),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: AppTheme.light,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Sticky bottom save action bar is present and there is only one Teklifi Kaydet button
        expect(
          find.byKey(const ValueKey('quote_sticky_action_bar')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('quote_submit_button')),
          findsOneWidget,
        );
        expect(find.text('Teklifi Kaydet'), findsOneWidget);

        // 2. Last form field (Ek Notlar) can be scrolled into view above the sticky bar
        final notesField = find.widgetWithText(TextFormField, 'Ek Notlar');
        await tester.ensureVisible(notesField);
        await tester.pumpAndSettle();
        final notesBottom = tester.getBottomLeft(notesField).dy;
        final stickyTop = tester
            .getTopLeft(find.byKey(const ValueKey('quote_sticky_action_bar')))
            .dy;
        expect(notesBottom, lessThanOrEqualTo(stickyTop));

        // 3. Narrow window does not overflow sticky bar
        tester.view.physicalSize = const Size(420, 800);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        tester.view.physicalSize = const Size(1440, 1000);
        await tester.pumpAndSettle();

        // 4. TP-018B: search product by typing -> thumbnail appears, internal v075 is hidden
        final productSearch = find.widgetWithText(TextField, 'Ürün ara');
        await tester.ensureVisible(productSearch);
        await tester.pumpAndSettle();
        await tester.enterText(productSearch, 'DS-2CD2T43G2');
        await tester.pumpAndSettle();
        expect(find.textContaining('v075|'), findsNothing);
        await tester.tap(find.textContaining('DS-2CD2T43G2-2I').last);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('quote_item_image_101')),
          findsOneWidget,
        );

        // Switch to product without image -> thumbnail disappears without placeholder
        await tester.enterText(
          find.widgetWithText(TextField, 'Ürün ara'),
          'devreye',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Devreye Alma Hizmeti').last);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('quote_item_image_101')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('quote_item_image_102')),
          findsNothing,
        );
        expect(find.text('Ürün görseli bulunmuyor'), findsNothing);

        // 5. TP-018A: tek KDV anahtarı; yeni teklifte varsayılan KAPALI
        final showVatSwitch = find.byKey(
          const ValueKey('quote_show_vat_switch'),
        );
        await tester.ensureVisible(showVatSwitch);
        await tester.pumpAndSettle();
        expect(find.text('KDV: Kapalı'), findsOneWidget);
        expect(find.text('KDV (USD karşılığı)'), findsNothing);
        expect(find.text('Toplam KDV (TL)'), findsNothing);
        expect(find.text('Genel Toplam (USD karşılığı)'), findsOneWidget);

        await tester.tap(showVatSwitch);
        await tester.pumpAndSettle();
        expect(find.text('KDV: Açık'), findsOneWidget);
        expect(find.text('KDV (USD karşılığı)'), findsOneWidget);
        expect(find.text('Toplam KDV (TL)'), findsOneWidget);

        await tester.tap(showVatSwitch);
        await tester.pumpAndSettle();
        expect(find.text('KDV (USD karşılığı)'), findsNothing);

        // 6. Attempting to save when Firma is not selected shows warning, scrolls, and acquires focus
        await tester.tap(find.byKey(const ValueKey('quote_submit_button')));
        await tester.pumpAndSettle();

        expect(find.text('Firma seçmeniz gerekiyor.'), findsWidgets);
        // TP-018C: aranabilir firma alanı odak alır.
        final customerField = find.byKey(
          const ValueKey('quote_customer_field'),
        );
        expect(customerField, findsOneWidget);
        expect(
          tester.widget<TextField>(customerField).focusNode!.hasFocus,
          isTrue,
        );

        // 7. Complete required fields and save in CREATE mode via sticky button -> persists show_vat=false
        ScaffoldMessenger.of(tester.element(customerField)).clearSnackBars();
        await tester.pumpAndSettle();

        await tester.enterText(customerField, 'gude');
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Gude Teknoloji Ltd').last);
        await tester.pumpAndSettle();

        final titleField = find.byKey(const ValueKey('quote_title_field'));
        await tester.ensureVisible(titleField);
        await tester.pumpAndSettle();
        await tester.enterText(titleField, 'Yeni Kamera Teklifi');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('quote_submit_button')));
        await tester.pumpAndSettle();

        expect(quoteProvider.lastCreatedData, isNotNull);
        expect(quoteProvider.lastCreatedData!['show_vat'], isFalse);
        expect(find.text('QUOTES_LIST'), findsOneWidget);

        // 8. Open EDIT mode for quote 42 (which has showVat: false) -> loads showVat=false and updates via sticky button
        router.go('/quotes/42/edit');
        await tester.pumpAndSettle();

        expect(find.text('Teklifi Güncelle'), findsOneWidget);
        expect(find.text('KDV (USD karşılığı)'), findsNothing);

        await tester.tap(find.byKey(const ValueKey('quote_submit_button')));
        await tester.pumpAndSettle();

        expect(quoteProvider.lastUpdatedId, 42);
        expect(quoteProvider.lastUpdatedData, isNotNull);
        expect(quoteProvider.lastUpdatedData!['show_vat'], isFalse);
      },
    );

    testWidgets(
      'Quote.fromJson, QuoteDetailScreen, and QuoteDocumentService persist and honor showVat=false across UI and PDF',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final parsedHiddenVat = Quote.fromJson({
          'id': 999,
          'customer_id': 1,
          'quote_code': 'TEK-999',
          'title': 'KDV Gizli Teklif',
          'customer_company_name': 'Gude Teknoloji Ltd',
          'subtotal_usd': 100,
          'subtotal': 3800,
          'vat_total_usd': 20,
          'vat_total': 760,
          'total_amount_usd': 120,
          'total_amount': 4560,
          'exchange_rate': 38,
          'status': 'draft',
          'prices_include_vat': false,
          'show_vat': false,
          'created_at': '2026-03-24T10:00:00Z',
          'items': [
            {
              'product_code': 'DS-2CD1023G2-LIUF',
              'description': '2 MP IP Kamera',
              'quantity': 1,
              'unit': 'Adet',
              'unit_price_usd': 100,
              'unit_price': 3800,
              'vat_rate': 20,
              'total_price_usd': 120,
              'total_price': 4560,
            },
          ],
        });

        expect(parsedHiddenVat.showVat, isFalse);
        expect(QuoteDocumentService.shouldShowVat(parsedHiddenVat), isFalse);

        // Verify PDF headers, summary rows, and condition lines omit KDV when showVat=false
        expect(
          QuoteDocumentService.itemTableHeaders(showVat: false),
          isNot(contains('KDV')),
        );
        expect(
          QuoteDocumentService.itemTableHeaders(showVat: true),
          contains('KDV'),
        );
        expect(
          QuoteDocumentService.summaryRowLabels(parsedHiddenVat),
          equals(['Genel Toplam (USD karşılığı)', 'Genel Toplam (TL)']),
        );
        // TP-018A: KDV kapalı teklif belgesi açıkça "KDV hariçtir" der,
        // hiçbir yerde "dahildir" demez.
        final conditionsHidden = QuoteDocumentService.conditionTexts(
          parsedHiddenVat,
        );
        expect(conditionsHidden, contains('Fiyatlar KDV hariçtir.'));
        expect(
          conditionsHidden.any((line) => line.contains('dahildir')),
          isFalse,
        );

        final pdfBytes = await QuoteDocumentService.buildQuotePdf(
          quote: parsedHiddenVat,
          customer: null,
          user: null,
        );
        expect(pdfBytes, isNotEmpty);
        expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

        // Verify QuoteDetailScreen hides KDV info panel, item KDV pill, and Ara Toplam / KDV summary rows
        final router = GoRouter(
          initialLocation: '/quotes/999',
          routes: [
            GoRoute(
              path: '/quotes/:id',
              builder: (_, state) => QuoteDetailScreen(
                quoteId: int.parse(state.pathParameters['id']!),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        final auth = AuthProvider();
        addTearDown(auth.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AuthProvider>.value(value: auth),
              ChangeNotifierProvider<CustomerProvider>(
                create: (_) => _StubCustomerProvider(),
              ),
              ChangeNotifierProvider<QuoteProvider>(
                create: (_) => _StubQuoteProvider([parsedHiddenVat]),
              ),
              ChangeNotifierProvider<InvoiceProvider>(
                create: (_) => _StubInvoiceProvider(),
              ),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: AppTheme.light,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('KDV Gizli Teklif'), findsWidgets);
        expect(find.text('KDV Dahil'), findsNothing);
        expect(find.textContaining('KDV %'), findsNothing);
        expect(find.text('KDV (USD karşılığı)'), findsNothing);
        expect(find.text('Toplam KDV (TL)'), findsNothing);
        expect(find.text('Genel Toplam (USD karşılığı)'), findsOneWidget);
        expect(find.text('Genel Toplam (TL)'), findsOneWidget);
      },
    );

    testWidgets(
      'TP-015C: QuoteFormScreen and QuoteDetailScreen isolate saved revision snapshot from live catalog/customer changes and display historical revision chain (R0 -> R3)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final r0 = Quote(
          id: 100,
          customerId: 1,
          quoteCode: 'GUDE2609291001-R0',
          revisionNumber: 0,
          rootQuoteId: null,
          parentQuoteId: null,
          title: 'Teklif R0',
          customerCompanyName: 'Eski Firma Snapshot A.Ş.',
          subtotalUsd: 100,
          subtotal: 3450,
          vatTotalUsd: 20,
          vatTotal: 690,
          totalAmountUsd: 120,
          totalAmount: 4140,
          exchangeRate: 34.50,
          exchangeRateDate: null,
          exchangeRateSource: 'TCMB',
          status: 'sent',
          pricesIncludeVat: true,
          showVat: true,
          createdAt: DateTime(2026, 9, 20),
          items: const [
            QuoteItem(
              id: 1,
              productCode: 'CAM-A-01',
              description: 'Kamera A Eski Ad',
              quantity: 1,
              unit: 'Adet',
              sourceListPrice: 100,
              sourceUnitPrice: 100,
              unitPriceUsd: 100,
              unitPrice: 3450,
              vatRate: 20,
              totalPriceUsd: 120,
              totalPrice: 4140,
            ),
          ],
        );

        final r1 = Quote(
          id: 101,
          customerId: 1,
          quoteCode: 'GUDE2609291001-R1',
          revisionNumber: 1,
          rootQuoteId: 100,
          parentQuoteId: 100,
          title: 'Teklif R1',
          customerCompanyName: 'Eski Firma Snapshot A.Ş.',
          subtotalUsd: 200,
          subtotal: 7200,
          vatTotalUsd: 40,
          vatTotal: 1440,
          totalAmountUsd: 240,
          totalAmount: 8640,
          exchangeRate: 36.0,
          status: 'sent',
          pricesIncludeVat: true,
          showVat: false,
          createdAt: DateTime(2026, 9, 21),
          items: r0.items,
        );

        final r2 = Quote(
          id: 102,
          customerId: 1,
          quoteCode: 'GUDE2609291001-R2',
          revisionNumber: 2,
          rootQuoteId: 100,
          parentQuoteId: 101,
          title: 'Teklif R2',
          customerCompanyName: 'Eski Firma Snapshot A.Ş.',
          subtotalUsd: 300,
          subtotal: 11400,
          vatTotalUsd: 60,
          vatTotal: 2280,
          totalAmountUsd: 360,
          totalAmount: 13680,
          exchangeRate: 38.0,
          status: 'draft',
          pricesIncludeVat: true,
          showVat: false,
          createdAt: DateTime(2026, 9, 22),
          items: r0.items,
        );

        final quoteProvider = _StubQuoteProvider([r2, r1, r0]);
        expect(
          quoteProvider.revisionChainFor(r0).map((q) => q.revisionNumber),
          [0, 1, 2],
        );
        expect(quoteProvider.isHistoricalRevision(r0), isTrue);
        expect(quoteProvider.isHistoricalRevision(r2), isFalse);
        expect(quoteProvider.nextRevisionNumberFor(r0), 3);

        // Live customer and live product catalog have mutated names/codes/prices
        final liveCustomerProvider = _StubCustomerProvider(const [
          Customer(
            id: 1,
            customerCode: 'MUS-001',
            fullName: 'Yeni Canlı Firma A.Ş.',
          ),
        ]);
        final liveProductProvider = _StubProductProvider([
          Product(
            id: 50,
            name: 'Kamera B Yeni Ad',
            productType: 'inventory',
            sku: 'CAM-A-01',
            modelCode: 'CAM-B-NEW-MODEL',
            unit: 'Adet',
            servicePriceUsd: 250.0,
            sitePriceUsd: 250.0,
            priceCurrency: 'USD',
            vatRate: 20,
            trackInventory: true,
            stockQuantity: 10,
            reorderLevel: 2,
            isActive: true,
            createdAt: DateTime(2026, 9, 25),
          ),
        ]);

        final router = GoRouter(
          initialLocation: '/quotes/100',
          routes: [
            GoRoute(
              path: '/quotes',
              builder: (_, _) => const Scaffold(body: Text('Teklif Listesi')),
            ),
            GoRoute(
              path: '/quotes/:id',
              builder: (_, state) => QuoteDetailScreen(
                quoteId: int.parse(state.pathParameters['id']!),
              ),
            ),
            GoRoute(
              path: '/quotes/:id/edit',
              builder: (_, state) => QuoteFormScreen(
                quoteId: int.parse(state.pathParameters['id']!),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        final auth = AuthProvider();
        addTearDown(auth.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AuthProvider>.value(value: auth),
              ChangeNotifierProvider<CustomerProvider>.value(
                value: liveCustomerProvider,
              ),
              ChangeNotifierProvider<ProductProvider>.value(
                value: liveProductProvider,
              ),
              ChangeNotifierProvider<QuoteProvider>.value(value: quoteProvider),
              ChangeNotifierProvider<InvoiceProvider>(
                create: (_) => _StubInvoiceProvider(),
              ),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: AppTheme.light,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. QuoteDetailScreen shows frozen customer snapshot, historical badge (R0), R3 warning, and revision history
        expect(
          find.textContaining('Eski Firma Snapshot A.Ş. için hazırlanan'),
          findsOneWidget,
        );
        expect(find.text('R0 (Geçmiş)'), findsOneWidget);
        expect(find.textContaining('R3 oluşturulur'), findsOneWidget);
        expect(find.text('Revizyon Geçmişi (3)'), findsOneWidget);

        // 2. Navigate to edit R0 (/quotes/100/edit)
        router.go('/quotes/100/edit');
        await tester.pumpAndSettle();

        // Historical revision banner is shown on QuoteFormScreen
        expect(
          find.textContaining('Geçmiş revizyon (R0) düzenleniyor'),
          findsOneWidget,
        );
        expect(find.textContaining('R3 oluşturulur'), findsOneWidget);

        // Line item still has frozen CAM-A-01 and Kamera A Eski Ad (not CAM-B-NEW-MODEL or Kamera B Yeni Ad)
        expect(find.text('CAM-A-01'), findsOneWidget);
        expect(find.text('CAM-B-NEW-MODEL'), findsNothing);
        expect(find.text('Kamera A Eski Ad'), findsOneWidget);

        // Submit R0 form and verify frozen customer snapshot & frozen exchange rate (34.50) are preserved
        final saveBtn = find.text('Teklifi Güncelle');
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(quoteProvider.lastUpdatedData, isNotNull);
        expect(
          quoteProvider.lastUpdatedData!['customer_company_name'],
          'Eski Firma Snapshot A.Ş.',
        );
        expect(quoteProvider.lastUpdatedData!['exchange_rate'], 34.50);
        final savedItems = quoteProvider.lastUpdatedData!['items'] as List;
        expect(savedItems.first['product_code'], 'CAM-A-01');
        expect(savedItems.first['description'], 'Kamera A Eski Ad');
        expect(savedItems.first['source_unit_price'], 100.0);
      },
    );
  });
}
