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
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/visit.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/visit_provider.dart';
import 'package:teklif_pro/screens/visits/visit_form_screen.dart';

class _Customers extends CustomerProvider {
  @override
  List<Customer> get items => const [
    Customer(id: 1, customerCode: 'MUS-001', fullName: 'Anka Yapı'),
  ];

  @override
  bool get loading => false;

  @override
  Future<void> load() async {}
}

class _Products extends ProductProvider {
  @override
  List<Product> get items => [
    Product(
      id: 7,
      name: 'poe-switch-4p2',
      displayName: 'PoE Switch 4+2',
      sku: 'v075|genel|poe-switch-4p2|e662c9a1b2',
      brand: 'Hikvision',
      productType: 'inventory',
      unit: 'Adet',
      servicePriceUsd: 12.5,
      sitePriceUsd: 12.5,
      priceCurrency: 'USD',
      vatRate: 20,
      trackInventory: false,
      stockQuantity: 0,
      reorderLevel: 0,
      isActive: true,
      createdAt: DateTime(2026),
    ),
  ];

  @override
  bool get loading => false;

  @override
  Future<void> load() async {}
}

class _Visits extends VisitProvider {
  Map<String, dynamic>? created;
  ServiceVisit? saved;

  @override
  List<ServiceVisit> get items => const [];

  @override
  Future<void> load() async {}

  @override
  ServiceVisit? get lastSaved => saved;

  @override
  Future<void> create(Map<String, dynamic> data) async {
    created = data;
    saved = ServiceVisit(
      id: 900,
      customerId: data['customer_id'] as int,
      scheduledDate: DateTime(2026, 9, 30),
      status: 'scheduled',
      laborAmountUsd: 0,
      laborAmount: 0,
      vatRate: 20,
      materialTotalUsd: 0,
      materialTotal: 0,
      vatTotalUsd: 0,
      vatTotal: 0,
      grandTotalUsd: 0,
      grandTotal: 0,
      createdAt: DateTime(2026, 9, 30),
      items: const [],
    );
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  Future<_Visits> pumpForm(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'last_cached_usd_try': jsonEncode({
        'base_currency': 'USD',
        'quote_currency': 'TRY',
        'rate': 40.0,
        'rate_date': '2026-09-30T00:00:00.000',
        'source': 'TCMB',
      }),
    });
    await Storage.init();
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final visits = _Visits();
    final router = GoRouter(
      initialLocation: '/visits/new',
      routes: [
        GoRoute(
          path: '/visits',
          builder: (_, _) => const Scaffold(body: Text('SERVIS_LISTESI')),
        ),
        GoRoute(
          path: '/visits/new',
          builder: (_, _) => const VisitFormScreen(),
        ),
        GoRoute(
          path: '/visits/:id',
          builder: (_, s) =>
              Scaffold(body: Text('SERVIS_DETAY_${s.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CustomerProvider>(create: (_) => _Customers()),
          ChangeNotifierProvider<ProductProvider>(create: (_) => _Products()),
          ChangeNotifierProvider<VisitProvider>.value(value: visits),
        ],
        child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
      ),
    );
    await tester.pumpAndSettle();
    return visits;
  }

  testWidgets('kur tek şeritte; eski kur kartı ve büyük üst düğmeler yok', (
    tester,
  ) async {
    await pumpForm(tester);
    expect(find.byKey(const ValueKey('visit_rate_strip')), findsOneWidget);
    expect(find.text('TCMB Kur Bilgisi'), findsNothing);
    expect(find.text('Bülten Tarihi'), findsNothing);
    expect(find.textContaining('Kaydetmeden önce kur değişirse'), findsNothing);
    // "Yeni Firma" yalnız firma alanının yanında (tek kopya).
    expect(find.text('Yeni Firma'), findsOneWidget);
    expect(find.text('Firma Ekle'), findsNothing);
  });

  testWidgets(
    'firma ara → ürün ara → kaydet → servis detayı; SKU ve yuvarlama satırı yok',
    (tester) async {
      final visits = await pumpForm(tester);

      await tester.enterText(
        find.byKey(const ValueKey('quote_customer_field')),
        'Anka',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anka Yapı').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Ürün ara'), 'poe');
      await tester.pumpAndSettle();
      await tester.tap(find.text('PoE Switch 4+2').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('v075|'), findsNothing);

      await tester.enterText(find.widgetWithText(TextFormField, 'Miktar'), '2');
      await tester.pumpAndSettle();
      // 2 × 12,5 USD × 40 = 1.000 TL; KDV %20 → 1.200 TL.
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('visit_final_total')))
            .data,
        '1.200 TL',
      );
      expect(find.text('Yuvarlama'), findsNothing);

      final save = find.byKey(const ValueKey('visit_submit_button'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.text('SERVIS_DETAY_900'), findsOneWidget);
      expect(visits.created!['customer_id'], 1);
      final item = (visits.created!['items'] as List).single as Map;
      expect(item['quantity'], 2);
      expect(item['unit_price_usd'], 12.5);
    },
  );

  testWidgets('kaydedilmemiş değişiklikte sistem geri önce sorar', (
    tester,
  ) async {
    await pumpForm(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Şikayet / Talep'),
      'Kamera görüntü vermiyor',
    );
    await tester.pump();

    await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Kaydedilmemiş değişiklikler'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('visit_leave_stay')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('visit_submit_button')), findsOneWidget);

    // Ana Panel yerine üst liste bağlantısı da aynı soruyu sorar.
    await tester.tap(find.text('Servisler'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('visit_leave_discard')));
    await tester.pumpAndSettle();
    expect(find.text('SERVIS_LISTESI'), findsOneWidget);
  });

  testWidgets('değişiklik yoksa geri sormadan listeye döner', (tester) async {
    await pumpForm(tester);
    await tester.tap(find.byTooltip('Geri (Servisler)'));
    await tester.pumpAndSettle();
    expect(find.text('SERVIS_LISTESI'), findsOneWidget);
  });
}
