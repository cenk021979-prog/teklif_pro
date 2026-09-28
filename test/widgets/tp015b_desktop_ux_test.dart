import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/app_theme.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/customer.dart';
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
import 'package:teklif_pro/screens/quotes/quote_form_screen.dart';
import 'package:teklif_pro/screens/quotes/widgets/quick_quote_dialog.dart';
import 'package:teklif_pro/services/quick_quote_service.dart';
import 'package:teklif_pro/services/quote_document_service.dart';

class _StubCustomerProvider extends CustomerProvider {
  final List<Customer> _customers;
  _StubCustomerProvider([List<Customer>? customers])
      : _customers = customers ??
            const [
              Customer(id: 1, fullName: 'Gude Teknoloji Ltd'),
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
  @override
  List<Quote> get items => const [];

  @override
  Future<void> load() async {}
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
  });

  group('TP-015B Desktop UX & Acceptance Tests', () {
    testWidgets(
      'Home top 4 status cards are clickable across full card and Hızlı Başlangıç is simplified',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        String currentLocation = '/';
        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const DashboardScreen(),
            ),
            GoRoute(
              path: '/products',
              builder: (_, _) {
                currentLocation = '/products';
                return const Scaffold(body: Text('PAGE_PRODUCTS'));
              },
            ),
            GoRoute(
              path: '/customers',
              builder: (_, _) {
                currentLocation = '/customers';
                return const Scaffold(body: Text('PAGE_CUSTOMERS'));
              },
            ),
            GoRoute(
              path: '/service-requests',
              builder: (_, _) {
                currentLocation = '/service-requests';
                return const Scaffold(body: Text('PAGE_SERVICE_REQUESTS'));
              },
            ),
            GoRoute(
              path: '/quotes',
              builder: (_, _) {
                currentLocation = '/quotes';
                return const Scaffold(body: Text('PAGE_QUOTES'));
              },
            ),
            GoRoute(
              path: '/quotes/new',
              builder: (_, _) {
                currentLocation = '/quotes/new';
                return const Scaffold(body: Text('PAGE_QUOTES_NEW'));
              },
            ),
            GoRoute(
              path: '/visits/new',
              builder: (_, _) {
                currentLocation = '/visits/new';
                return const Scaffold(body: Text('PAGE_VISITS_NEW'));
              },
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
              ChangeNotifierProvider<ServiceRequestProvider>(
                create: (_) => _StubServiceRequestProvider(),
              ),
              ChangeNotifierProvider<QuoteProvider>(
                create: (_) => _StubQuoteProvider(),
              ),
              ChangeNotifierProvider<VisitProvider>(
                create: (_) => _StubVisitProvider(),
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

        // Hızlı Başlangıç sadeleştirme: Şirket Ekle kaldırıldı, Ürün Kataloğu tekrarı kaldırıldı
        expect(find.text('Şirket Ekle'), findsNothing);
        expect(find.text('Ürün Kataloğu'), findsOneWidget);
        expect(find.text('Teklif Hazırla'), findsWidgets);
        expect(find.text('Servis Formu Hazırla'), findsWidgets);

        // Top 4 status cards have equal height and full-card InkWell
        final statProducts = find.byKey(const ValueKey('home_stat_products'));
        final statCustomers = find.byKey(const ValueKey('home_stat_customers'));
        final statRequests =
            find.byKey(const ValueKey('home_stat_service_requests'));
        final statQuotes =
            find.byKey(const ValueKey('home_stat_pending_quotes'));

        expect(statProducts, findsOneWidget);
        expect(statCustomers, findsOneWidget);
        expect(statRequests, findsOneWidget);
        expect(statQuotes, findsOneWidget);

        final h1 = tester.getSize(statProducts).height;
        expect(tester.getSize(statCustomers).height, closeTo(h1, 0.1));
        expect(tester.getSize(statRequests).height, closeTo(h1, 0.1));
        expect(tester.getSize(statQuotes).height, closeTo(h1, 0.1));

        // 1. Ürün Kataloğu -> /products
        await tester.tap(statProducts);
        await tester.pumpAndSettle();
        expect(currentLocation, '/products');

        router.go('/');
        await tester.pumpAndSettle();

        // 2. Müşteri -> /customers
        await tester.tap(statCustomers);
        await tester.pumpAndSettle();
        expect(currentLocation, '/customers');

        router.go('/');
        await tester.pumpAndSettle();

        // 3. Aktif Talep -> /service-requests
        await tester.tap(statRequests);
        await tester.pumpAndSettle();
        expect(currentLocation, '/service-requests');

        router.go('/');
        await tester.pumpAndSettle();

        // 4. Bekleyen Teklif -> /quotes
        await tester.tap(statQuotes);
        await tester.pumpAndSettle();
        expect(currentLocation, '/quotes');
      },
    );

    testWidgets(
      'Quick Quote aligns columns with fixed image slot width and updates thumbnail on model change',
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

        // Image slot exists for both rows (with image and without image) with identical width (52)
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

        // Switch camera model to camNoImg -> thumbnail disappears but column alignment stays identical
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

        // Apply to quote -> verify description does not duplicate identical name & offerDescription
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
      'Product selectionLabel and quoteDescription hide internal v075 SKU and deduplicate identical lines',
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
      },
    );

    testWidgets(
      'QuoteFormScreen shows selected product thumbnail, validates missing customer with scroll/focus, and supports VAT toggle',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 2800);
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

        final router = GoRouter(
          initialLocation: '/quotes/new',
          routes: [
            GoRoute(
              path: '/quotes/new',
              builder: (_, _) => const QuoteFormScreen(quoteId: null),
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
              ChangeNotifierProvider<QuoteProvider>(
                create: (_) => _StubQuoteProvider(),
              ),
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

        // 2. Select product with image -> thumbnail appears, internal v075 is hidden, description is deduplicated
        final productDropdown = find.widgetWithText(
          DropdownButtonFormField<int?>,
          'Kayıtlı Ürün',
        );
        await tester.ensureVisible(productDropdown);
        await tester.pumpAndSettle();
        expect(productDropdown, findsOneWidget);
        expect(
          find.byKey(const ValueKey('quote_item_image_101')),
          findsNothing,
        );

        await tester.tap(productDropdown);
        await tester.pumpAndSettle();
        expect(find.textContaining('v075|'), findsNothing);
        await tester.tap(find.textContaining('DS-2CD2T43G2-2I').last);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('quote_item_image_101')),
          findsOneWidget,
        );

        // Switch to product without image -> thumbnail disappears without placeholder
        await tester.tap(productDropdown);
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

        // 3. VAT (KDV) display toggle in summary panel
        final showVatSwitch =
            find.byKey(const ValueKey('quote_show_vat_switch'));
        await tester.ensureVisible(showVatSwitch);
        await tester.pumpAndSettle();
        expect(find.text('KDV (USD karşılığı)'), findsOneWidget);
        expect(find.text('Toplam KDV (TL)'), findsOneWidget);
        expect(showVatSwitch, findsOneWidget);

        await tester.tap(showVatSwitch);
        await tester.pumpAndSettle();

        expect(find.text('KDV (USD karşılığı)'), findsNothing);
        expect(find.text('Toplam KDV (TL)'), findsNothing);
        expect(find.text('Genel Toplam (USD karşılığı)'), findsOneWidget);

        // 4. Attempting to save when Firma is not selected shows warning, sets error state, and scrolls/focuses Firma
        await tester.tap(find.byKey(const ValueKey('quote_submit_button')));
        await tester.pumpAndSettle();

        expect(find.text('Firma seçmeniz gerekiyor.'), findsWidgets);
        expect(
          find.byKey(const ValueKey('customer_dropdown_null')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'QuoteDocumentService respects showVat preference when building PDF',
      () async {
        final quote = Quote(
          id: 999,
          customerId: 1,
          quoteCode: 'TEK-999',
          title: 'KDV Tercih Testi',
          customerCompanyName: 'Gude Teknoloji Ltd',
          subtotalUsd: 100,
          subtotal: 3800,
          vatTotalUsd: 20,
          vatTotal: 760,
          totalAmountUsd: 120,
          totalAmount: 4560,
          exchangeRate: 38,
          status: 'draft',
          pricesIncludeVat: false,
          createdAt: DateTime(2026, 3, 24),
          items: const [
            QuoteItem(
              productCode: 'DS-2CD1023G2-LIUF',
              description: '2 MP IP Kamera',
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

        QuoteDocumentService.setQuoteVatVisibility(999, false);
        expect(QuoteDocumentService.shouldShowVat(quote), isFalse);

        final pdfBytes = await QuoteDocumentService.buildQuotePdf(
          quote: quote,
          customer: null,
          user: null,
        );
        expect(pdfBytes, isNotEmpty);
        expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

        QuoteDocumentService.setQuoteVatVisibility(999, true);
        expect(QuoteDocumentService.shouldShowVat(quote), isTrue);
      },
    );
  });
}
