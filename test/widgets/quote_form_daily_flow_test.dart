import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/exchange_rate_snapshot.dart';
import 'package:teklif_pro/core/customer_match.dart';
import 'package:teklif_pro/core/product_search.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/quote_provider.dart';
import 'package:teklif_pro/screens/quotes/quote_form_screen.dart';
import 'package:teklif_pro/screens/quotes/quote_detail_screen.dart';

Product catalogProduct(
  int id, {
  required String name,
  String? sku,
  String? brand,
  String? displayName,
  double listPrice = 100,
  bool isActive = true,
}) => Product.fromJson({
  'id': id,
  'name': name,
  'sku': sku ?? 'v075|hikvision|${name.toLowerCase()}|a1b2c3d4e5f6',
  'brand': brand,
  'display_name': displayName,
  'model_code': name.startsWith('DS-') ? name : null,
  'list_price': listPrice,
  'price_currency': 'USD',
  'vat_rate': 20,
  'unit': 'Adet',
  'is_active': isActive,
  'created_at': '2026-01-01T12:00:00Z',
});

final catalog = <Product>[
  catalogProduct(
    1,
    name: 'DS-2CD1023G2-LIUF',
    brand: 'Hikvision',
    displayName: '2MP Fixed Bullet Network Kamera',
    listPrice: 55,
  ),
  catalogProduct(
    2,
    name: 'DS-2CD1043G2-LIUF',
    brand: 'Hikvision',
    displayName: '4MP Fixed Bullet Network Kamera',
    listPrice: 75,
  ),
  catalogProduct(
    3,
    name: 'DS-7608NI-Q2/8P',
    brand: 'Hikvision',
    displayName: '8 Kanal PoE NVR',
    listPrice: 185,
  ),
  catalogProduct(4, name: 'Montaj Hizmeti', sku: 'SRV-01', listPrice: 20),
  catalogProduct(
    5,
    name: 'DS-2CD1023G0-IUF',
    brand: 'Hikvision',
    displayName: 'Pasif Eski Bullet',
    isActive: false,
  ),
];

class StubCustomers extends CustomerProvider {
  final List<Customer> list;
  final created = <Map<String, dynamic>>[];
  Object? createError;

  StubCustomers([List<Customer>? initial])
    : list = [
        ...(initial ??
            const [Customer(id: 1, fullName: 'Güde Teknoloji Ltd. Şti.')]),
      ];

  @override
  List<Customer> get items => list;

  @override
  Future<void> load() async {}

  @override
  Future<Customer> create(Map<String, dynamic> data) async {
    if (createError != null) throw createError!;
    created.add(data);
    final customer = Customer(
      id: 100 + created.length,
      fullName: data['full_name'] as String,
      contactName: data['contact_name'] as String?,
      phone: data['phone'] as String?,
      email: data['email'] as String?,
    );
    list.insert(0, customer);
    notifyListeners();
    return customer;
  }
}

class StubProducts extends ProductProvider {
  final List<Product> list;
  StubProducts(this.list);

  @override
  List<Product> get items => list;

  @override
  Future<void> load() async {}
}

class StubQuotes extends QuoteProvider {
  final List<Quote> list;
  Map<String, dynamic>? created;
  Map<String, dynamic>? updated;
  final statusCalls = <(int, String)>[];
  Quote? saved;
  List<String>? pricingWarnings;
  String? validationError;
  final revisionGets = <int>[];

  @override
  Quote? get lastSavedQuote => saved;

  StubQuotes([List<Quote>? initial]) : list = [...?initial];

  @override
  List<Quote> get items => list;

  @override
  Future<void> load() async {}

  @override
  Future<List<Quote>> loadRevisions(int id) async {
    final q = saved;
    if (q == null || q.id != id) return const [];
    revisionGets.add(id);
    final reloaded = _response(id, {
      'customer_id': q.customerId,
      'title': q.title,
    });
    list.removeWhere((item) => item.id == id);
    list.add(reloaded);
    notifyListeners();
    return [reloaded];
  }

  @override
  Future<Quote?> create(Map<String, dynamic> data) async {
    created = data;
    return _save(900, data);
  }

  @override
  Future<Quote?> update(int id, Map<String, dynamic> data) async {
    updated = data;
    return _save(id, data);
  }

  Quote _save(int id, Map<String, dynamic> data) {
    if (validationError != null) {
      final request = RequestOptions(path: '/quotes/$id');
      throw DioException(
        requestOptions: request,
        response: Response(
          requestOptions: request,
          statusCode: 422,
          data: {'detail': validationError},
        ),
      );
    }
    final response = _response(id, data, warnings: pricingWarnings);
    saved = response;
    list.removeWhere((item) => item.id == id);
    list.add(response);
    notifyListeners();
    return response;
  }

  Quote _response(
    int id,
    Map<String, dynamic> data, {
    List<String>? warnings,
  }) => Quote.fromJson({
    'id': id,
    'customer_id': data['customer_id'],
    'quote_code': 'TK-$id',
    'title': data['title'],
    'status': 'draft',
    'created_at': '2026-09-29T00:00:00Z',
    if (warnings != null) 'pricing_warnings': warnings,
  });
}

Future<({StubQuotes quotes, StubCustomers customers, GoRouter router})>
pumpForm(
  WidgetTester tester, {
  List<Customer>? customers,
  List<Quote>? quotes,
  String initial = '/quotes/new',
  Size size = const Size(1440, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final quoteProvider = StubQuotes(quotes);
  final customerProvider = StubCustomers(customers);
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/quotes',
        builder: (_, _) => const Scaffold(body: Text('TEKLIF_LISTESI')),
      ),
      GoRoute(path: '/quotes/new', builder: (_, _) => const QuoteFormScreen()),
      GoRoute(
        path: '/quotes/:id',
        builder: (_, s) => QuoteDetailScreen(
          quoteId: int.parse(s.pathParameters['id']!),
          warningVisit: s.extra,
        ),
      ),
      GoRoute(
        path: '/quotes/:id/edit',
        builder: (_, s) =>
            QuoteFormScreen(quoteId: int.parse(s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/panel',
        builder: (_, _) => const Scaffold(body: Text('PANEL')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<CustomerProvider>.value(value: customerProvider),
        ChangeNotifierProvider<ProductProvider>(
          create: (_) => StubProducts(catalog),
        ),
        ChangeNotifierProvider<QuoteProvider>.value(value: quoteProvider),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (quotes: quoteProvider, customers: customerProvider, router: router);
}

Finder productSearchField() => find.widgetWithText(TextField, 'Ürün ara');

String fieldText(WidgetTester tester, Finder finder) =>
    tester.widget<TextField>(finder).controller!.text;

Finder customerField() => find.byKey(const ValueKey('quote_customer_field'));

Future<void> pickCustomer(
  WidgetTester tester,
  String query,
  String name,
) async {
  await tester.ensureVisible(customerField());
  await tester.pumpAndSettle();
  await tester.enterText(customerField(), query);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

Future<void> fillManualLine(WidgetTester tester) async {
  final name = find.widgetWithText(TextFormField, 'Ürün / Hizmet Adı');
  await tester.ensureVisible(name);
  await tester.pumpAndSettle();
  await tester.enterText(name, 'Özel kablo çekimi');
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Liste Fiyatı (USD)'),
    '40',
  );
  await tester.pumpAndSettle();
}

Future<void> tapBack(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Geri (Teklifler)'));
  await tester.pumpAndSettle();
}

Quote savedQuote({int id = 42}) => Quote(
  id: id,
  customerId: 1,
  quoteCode: 'TK-42',
  title: 'Kayıtlı Teklif',
  customerCompanyName: 'Güde Teknoloji Ltd. Şti.',
  subtotalUsd: 100,
  subtotal: 4000,
  vatTotalUsd: 20,
  vatTotal: 800,
  totalAmountUsd: 120,
  totalAmount: 4800,
  exchangeRate: 40,
  exchangeRateDate: DateTime(2026, 9, 29),
  exchangeRateSource: 'TCMB',
  status: 'draft',
  pricesIncludeVat: false,
  showVat: false,
  createdAt: DateTime(2026, 9, 29),
  items: const [
    QuoteItem(
      productCode: 'SRV-01',
      description: 'Montaj Hizmeti',
      quantity: 1,
      unit: 'Adet',
      sourceListPrice: 100,
      sourceUnitPrice: 100,
      unitPriceUsd: 100,
      unitPrice: 4000,
      vatRate: 20,
      totalPriceUsd: 120,
      totalPrice: 4800,
    ),
  ],
);

DioException conflict(String detail) => DioException(
  requestOptions: RequestOptions(path: '/customers/'),
  response: Response(
    requestOptions: RequestOptions(path: '/customers/'),
    statusCode: 409,
    data: {'detail': detail},
  ),
);

void main() {
  setUpAll(() async {
    // Kur ağdan alınamazsa uygulama son önbellek kurunu kullanır.
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
    await initializeDateFormatting('tr_TR');
    await Storage.saveLastUsdTry(
      jsonEncode(
        ExchangeRateSnapshot(
          baseCurrency: 'USD',
          quoteCurrency: 'TRY',
          rate: 40.0,
          rateDate: DateTime(2026, 9, 29),
          source: 'TCMB',
        ).toJson(),
      ),
    );
  });

  group('TP-018B arama sıralaması', () {
    List<String> codes(String query) =>
        searchProducts(catalog.where((p) => p.isActive), query)
            .map(
              (p) => p.presentationCode.isEmpty ? p.name : p.presentationCode,
            )
            .toList();

    test('model parçası, tam model, marka ve tip ile bulur', () {
      expect(codes('1023'), ['DS-2CD1023G2-LIUF']);
      expect(codes('DS-2CD1023G2-LIUF'), ['DS-2CD1023G2-LIUF']);
      expect(codes('ds-2cd1023g2-liuf'), ['DS-2CD1023G2-LIUF']);
      expect(codes('Hikvision'), hasLength(3));
      expect(codes('bullet'), ['DS-2CD1023G2-LIUF', 'DS-2CD1043G2-LIUF']);
      expect(codes('montaj'), ['SRV-01']);
    });

    test('model koduyla başlayan sonuç öne gelir; boş sorgu sonuç vermez', () {
      expect(codes('DS-76').first, 'DS-7608NI-Q2/8P');
      expect(searchProducts(catalog, ''), isEmpty);
      expect(searchProducts(catalog, '   '), isEmpty);
    });
  });

  group('TP-018B teklif satırında ürün arama', () {
    testWidgets(
      'yaz → ok → Enter ile seçer, dahili SKU görünmez, imleç miktara geçer',
      (tester) async {
        await pumpForm(tester);
        final search = productSearchField();
        await tester.ensureVisible(search);
        await tester.enterText(search, 'bullet');
        await tester.pumpAndSettle();

        expect(find.text('Hikvision · DS-2CD1023G2-LIUF'), findsOneWidget);
        expect(find.text('Hikvision · DS-2CD1043G2-LIUF'), findsOneWidget);
        expect(find.textContaining('v075'), findsNothing);
        expect(find.textContaining('Pasif Eski'), findsNothing);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        // Enter: masaüstünde TextField gönder işlemini tetikler.
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();

        // İkinci sonuç (4MP) seçildi; satır alanları dolduruldu.
        expect(
          find.widgetWithText(TextFormField, 'DS-2CD1043G2-LIUF'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(TextFormField, '4MP Fixed Bullet Network Kamera'),
          findsOneWidget,
        );
        expect(find.widgetWithText(TextFormField, '75'), findsOneWidget);
        expect(
          fieldText(tester, productSearchField()),
          'Hikvision · DS-2CD1043G2-LIUF · 4MP Fixed Bullet Network Kamera',
        );
        final qty = tester.widget<TextField>(
          find.descendant(
            of: find.widgetWithText(TextFormField, 'Miktar'),
            matching: find.byType(TextField),
          ),
        );
        expect(qty.focusNode!.hasFocus, isTrue);
      },
    );

    testWidgets('fare ile tıklayarak seçer; pasif ürün listelenmez', (
      tester,
    ) async {
      await pumpForm(tester);
      await tester.ensureVisible(productSearchField());
      await tester.enterText(productSearchField(), '1023');
      await tester.pumpAndSettle();
      expect(find.textContaining('Pasif Eski'), findsNothing);
      await tester.tap(find.text('Hikvision · DS-2CD1023G2-LIUF'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, 'DS-2CD1023G2-LIUF'),
        findsOneWidget,
      );
    });

    testWidgets('manuel kalem: ürün seçmeden yazılan satır korunur', (
      tester,
    ) async {
      await pumpForm(tester);
      // Aramada sonuç yok; kullanıcı açıklamayı elle girer.
      await tester.ensureVisible(productSearchField());
      await tester.enterText(productSearchField(), 'olmayan ürün xyz');
      await tester.pumpAndSettle();
      expect(find.text('Hikvision · DS-2CD1023G2-LIUF'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ürün / Hizmet Adı'),
        'Özel kablo çekimi',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Liste Fiyatı (USD)'),
        '40',
      );
      await tester.pumpAndSettle();
      // Arama metni odak kaybında temizlenir; manuel satır bozulmaz.
      expect(fieldText(tester, productSearchField()), '');
      expect(
        find.widgetWithText(TextFormField, 'Özel kablo çekimi'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextFormField, '40'), findsOneWidget);
    });

    testWidgets('✕ ürün bağlantısını kaldırır, satır değerleri kalır', (
      tester,
    ) async {
      await pumpForm(tester);
      await tester.ensureVisible(productSearchField());
      await tester.enterText(productSearchField(), '7608');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hikvision · DS-7608NI-Q2/8P'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byTooltip('Ürün bağlantısını kaldır (manuel kalem)'),
      );
      await tester.pumpAndSettle();
      expect(fieldText(tester, productSearchField()), '');
      expect(
        find.widgetWithText(TextFormField, '8 Kanal PoE NVR'),
        findsOneWidget,
      );
    });

    testWidgets('Kalem Ekle yeni satırın arama kutusuna odaklanır', (
      tester,
    ) async {
      await pumpForm(tester);
      await tester.ensureVisible(find.text('Kalem Ekle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kalem Ekle'));
      await tester.pumpAndSettle();
      final fields = tester
          .widgetList<TextField>(productSearchField())
          .toList();
      expect(fields, hasLength(2));
      expect(fields.last.focusNode!.hasFocus, isTrue);
    });
  });

  group('TP-018C benzer firma', () {
    const existing = [
      Customer(id: 1, fullName: 'Güde Teknoloji Ltd. Şti.', taxNumber: '111'),
      Customer(id: 2, fullName: 'Acme Güvenlik Sistemleri A.Ş.'),
      Customer(id: 3, fullName: 'Deniz Lojistik'),
    ];

    test('şirket türü ekleri ve Türkçe harfler yok sayılır', () {
      expect(
        normalizeCompanyName('Güde Teknoloji Ltd. Şti.'),
        'gude teknoloji',
      );
      expect(normalizeCompanyName('GÜDE TEKNOLOJİ A.Ş.'), 'gude teknoloji');
    });

    test('benzer adları ve aynı vergi numarasını bulur, alakasızı bulmaz', () {
      expect(
        findSimilarCustomers('GÜDE TEKNOLOJİ A.Ş.', existing).map((c) => c.id),
        [1],
      );
      expect(findSimilarCustomers('Acme Güvenlik', existing).map((c) => c.id), [
        2,
      ]);
      expect(
        findSimilarCustomers(
          'Yeni Firma',
          existing,
          taxNumber: '111',
        ).map((c) => c.id),
        [1],
      );
      expect(findSimilarCustomers('Ankara Otomasyon', existing), isEmpty);
    });
  });

  group('TP-018C firma seçimi ve formdan çıkmadan yeni firma', () {
    testWidgets('boş firma alanına dokunma, Enter ve firma değiştirme', (
      tester,
    ) async {
      await pumpForm(tester, customers: const [
        Customer(id: 4, fullName: 'Alfa Sentetik'),
        Customer(id: 5, fullName: 'Beta Sentetik'),
      ]);
      await tester.ensureVisible(customerField());
      await tester.tap(customerField());
      await tester.pumpAndSettle();
      expect(find.text('Alfa Sentetik'), findsOneWidget);
      expect(find.text('Beta Sentetik'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(fieldText(tester, customerField()), 'Beta Sentetik');
      await tester.tap(find.text('Değiştir'));
      await tester.pumpAndSettle();
      expect(find.text('Alfa Sentetik'), findsOneWidget);
      await tester.tap(find.text('Alfa Sentetik'));
      await tester.pumpAndSettle();
      expect(fieldText(tester, customerField()), 'Alfa Sentetik');
    });

    testWidgets('aynı unvanlı firmalar telefondan aranır ve doğru kimlik kaydedilir', (
      tester,
    ) async {
      final ctx = await pumpForm(tester, customers: const [
        Customer(id: 4, fullName: 'Ortak Unvan', phone: '55510001'),
        Customer(id: 5, fullName: 'Ortak Unvan', phone: '55510002'),
      ]);
      await fillManualLine(tester);
      await pickCustomer(tester, '55510002', 'Ortak Unvan');
      final title = find.byKey(const ValueKey('quote_title_field'));
      await tester.ensureVisible(title);
      await tester.enterText(title, 'Sentetik teklif');
      final save = find.byKey(const ValueKey('quote_submit_button'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(ctx.quotes.created!['customer_id'], 5);
    });

    testWidgets('firma yazarak aranır ve seçilir', (tester) async {
      await pumpForm(tester);
      await pickCustomer(tester, 'güde', 'Güde Teknoloji Ltd. Şti.');
      expect(fieldText(tester, customerField()), 'Güde Teknoloji Ltd. Şti.');
    });

    testWidgets(
      'Yeni Firma diyaloğu: satırlar kalır, yeni firma seçili gelir',
      (tester) async {
        final ctx = await pumpForm(tester);
        await fillManualLine(tester);

        await tester.ensureVisible(
          find.byKey(const ValueKey('quote_new_customer_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('quote_new_customer_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Yeni Firma'), findsWidgets);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Firma Adı'),
          'Ankara Otomasyon',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Telefon'),
          '0312 000 00 00',
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('quick_customer_similar')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('quick_customer_save')));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(ctx.customers.created.single['full_name'], 'Ankara Otomasyon');
        expect(ctx.customers.created.single['phone'], '0312 000 00 00');
        expect(fieldText(tester, customerField()), 'Ankara Otomasyon');
        // Formdan çıkılmadı, satır yerinde.
        expect(find.text('TEKLIF_LISTESI'), findsNothing);
        expect(
          find.widgetWithText(TextFormField, 'Özel kablo çekimi'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'benzer firma uyarısı: "Bunu Seç" mevcut firmayı seçer, yeni kayıt açmaz',
      (tester) async {
        final ctx = await pumpForm(tester);
        await tester.ensureVisible(
          find.byKey(const ValueKey('quote_new_customer_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('quote_new_customer_button')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Firma Adı'),
          'GÜDE TEKNOLOJİ A.Ş.',
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('quick_customer_similar')),
          findsOneWidget,
        );
        expect(find.text('Yine de Kaydet'), findsOneWidget);
        await tester.tap(find.text('Bunu Seç'));
        await tester.pumpAndSettle();

        expect(ctx.customers.created, isEmpty);
        expect(fieldText(tester, customerField()), 'Güde Teknoloji Ltd. Şti.');
      },
    );

    testWidgets(
      'birebir çakışma (409) anlaşılır mesaj; teknik metin gösterilmez',
      (tester) async {
        final ctx = await pumpForm(tester);
        ctx.customers.createError = conflict(
          "'Deniz Lojistik' unvanına sahip müşteri zaten kayıtlı (ID: 7)",
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('quote_new_customer_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('quote_new_customer_button')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Firma Adı'),
          'Deniz Lojistik',
        );
        await tester.tap(find.byKey(const ValueKey('quick_customer_save')));
        await tester.pumpAndSettle();

        final error = tester.widget<Text>(
          find.byKey(const ValueKey('quick_customer_error')),
        );
        expect(error.data, contains('Bu isimde kayıtlı bir firma zaten var'));
        expect(find.textContaining('ID: 7'), findsNothing);
        expect(find.textContaining('unvanına sahip'), findsNothing);
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    );

    testWidgets('kaydedilir: manuel satır ve seçilen firma ile', (
      tester,
    ) async {
      final ctx = await pumpForm(tester);
      await fillManualLine(tester);
      await pickCustomer(tester, 'güde', 'Güde Teknoloji Ltd. Şti.');
      final title = find.byKey(const ValueKey('quote_title_field'));
      await tester.ensureVisible(title);
      await tester.enterText(title, 'Kablo işi');
      await tester.tap(find.byKey(const ValueKey('quote_submit_button')));
      await tester.pumpAndSettle();

      // TP-018E: kayıttan sonra listeye değil, kaydedilen teklifin detayına.
      final detail = tester.widget<QuoteDetailScreen>(find.byType(QuoteDetailScreen));
      expect(detail.quoteId, 900);
      expect(find.text('TEKLIF_LISTESI'), findsNothing);
      expect(find.text('Teklif kaydedildi · Fiyat uyarısı'), findsNothing);
      expect(ctx.quotes.created!['customer_id'], 1);
      final items = ctx.quotes.created!['items'] as List;
      expect(items.single['description'], 'Özel kablo çekimi');
      expect(items.single.containsKey('product_code'), isFalse);
      expect(items.single['source_list_price'], 40);
    });

    for (final edit in [false, true]) {
      testWidgets(
        '${edit ? 'güncelleme' : 'oluşturma'} sonrası fiyat uyarıları detayda görünür',
        (tester) async {
          final ctx = await pumpForm(
            tester,
            initial: edit ? '/quotes/42/edit' : '/quotes/new',
            quotes: [if (edit) savedQuote(), savedQuote(id: 99)],
          );
          ctx.quotes.pricingWarnings = [
            'Montaj hizmeti için fiyat alt sınırın altında.',
            'Kablo fiyatı alış fiyatının altında.',
          ];
          if (!edit) {
            await fillManualLine(tester);
            await pickCustomer(tester, 'güde', 'Güde Teknoloji Ltd. Şti.');
            final title = find.byKey(const ValueKey('quote_title_field'));
            await tester.ensureVisible(title);
            await tester.enterText(title, 'Montaj ve kablo');
          }
          await tester.tap(find.byKey(const ValueKey('quote_submit_button')));
          await tester.pumpAndSettle();

          final detail = tester.widget<QuoteDetailScreen>(
            find.byType(QuoteDetailScreen),
          );
          final id = edit ? 42 : 900;
          expect(detail.quoteId, id);
          expect(ctx.quotes.revisionGets, contains(id));
          final reloaded = ctx.quotes.items.firstWhere((quote) => quote.id == id);
          expect(reloaded.pricingWarnings, isEmpty);
          await tester.pump(const Duration(seconds: 20));
          final notice = find.text('Teklif kaydedildi · Fiyat uyarısı');
          expect(notice, findsOneWidget);
          for (final warning in ctx.quotes.pricingWarnings!) {
            expect(find.text(warning), findsOneWidget);
          }
          ctx.router.go('/quotes/99');
          await tester.pumpAndSettle();
          expect(notice, findsNothing);
          ctx.router.go('/quotes/$id', extra: detail.warningVisit);
          await tester.pumpAndSettle();
          expect(notice, findsNothing);
        },
      );
    }

    for (final (detail, expected) in [
      ('Montaj fiyatı alt sınırın altında.', 'Montaj fiyatı alt sınırın altında.'),
      ('request_validation_failed', 'Teklif kaydedilemedi'),
    ]) {
      testWidgets('422 kayıt reddi: $expected', (tester) async {
        final ctx = await pumpForm(
          tester,
          initial: '/quotes/42/edit',
          quotes: [savedQuote()],
        );
        ctx.quotes.validationError = detail;
        await tester.tap(find.byKey(const ValueKey('quote_submit_button')));
        await tester.pumpAndSettle();
        expect(find.byType(QuoteFormScreen), findsOneWidget);
        expect(find.widgetWithText(SnackBar, expected), findsOneWidget);
        expect(find.text('request_validation_failed'), findsNothing);
      });
    }
  });

  group('TP-018C kaydedilmemiş değişiklik uyarısı', () {
    testWidgets('değişiklik yoksa sormadan çıkar', (tester) async {
      await pumpForm(tester);
      await tapBack(tester);
      expect(find.text('TEKLIF_LISTESI'), findsOneWidget);
    });

    testWidgets(
      'değişiklik varsa sorar; "Formda Kal" korur, "Kaydetmeden Çık" çıkar',
      (tester) async {
        await pumpForm(tester);
        await fillManualLine(tester);

        await tapBack(tester);
        expect(find.text('Kaydedilmemiş değişiklikler'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('quote_leave_stay')));
        await tester.pumpAndSettle();
        expect(find.text('TEKLIF_LISTESI'), findsNothing);
        expect(
          find.widgetWithText(TextFormField, 'Özel kablo çekimi'),
          findsOneWidget,
        );

        await tapBack(tester);
        await tester.tap(find.byKey(const ValueKey('quote_leave_discard')));
        await tester.pumpAndSettle();
        expect(find.text('TEKLIF_LISTESI'), findsOneWidget);
      },
    );

    testWidgets('"Ana Panel" ile çıkış da korunur', (tester) async {
      await pumpForm(tester);
      await fillManualLine(tester);
      await tester.tap(find.text('Ana Panel'));
      await tester.pumpAndSettle();
      expect(find.text('Kaydedilmemiş değişiklikler'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('quote_leave_discard')));
      await tester.pumpAndSettle();
      expect(find.text('PANEL'), findsOneWidget);
    });

    testWidgets(
      'kayıtlı teklif açılıp değiştirilmeden çıkılırsa sormaz; değişince sorar',
      (tester) async {
        await pumpForm(
          tester,
          quotes: [savedQuote()],
          initial: '/quotes/42/edit',
        );
        expect(
          find.widgetWithText(TextFormField, 'Montaj Hizmeti'),
          findsOneWidget,
        );
        await tapBack(tester);
        expect(find.text('TEKLIF_LISTESI'), findsOneWidget);

        await pumpForm(
          tester,
          quotes: [savedQuote()],
          initial: '/quotes/42/edit',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Montaj Hizmeti'),
          'Montaj Hizmeti (2 kişi)',
        );
        await tester.pumpAndSettle();
        await tapBack(tester);
        expect(find.text('Kaydedilmemiş değişiklikler'), findsOneWidget);
      },
    );
  });

  group('TP-018E sade form', () {
    testWidgets('kur bilgisi tek şeritte; eski dört panel yok', (tester) async {
      await pumpForm(tester);
      expect(find.byKey(const ValueKey('quote_rate_strip')), findsOneWidget);
      expect(find.text('Bülten Tarihi'), findsNothing);
      expect(find.text('TCMB Kur Bilgisi'), findsNothing);
      expect(find.byTooltip('Kuru Yenile'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('seyrek işlemler "Diğer" menüsünde; ana ekranda görünmez', (
      tester,
    ) async {
      await pumpForm(tester);
      for (final label in [
        'Şablondan Ekle',
        'Şablon Kaydet',
        'Toplu İskonto',
      ]) {
        expect(find.text(label), findsNothing, reason: label);
      }
      // "Yeni Ürün" artık yalnız menüde (giriş bandındaki kopya kaldırıldı).
      expect(find.text('Yeni Ürün'), findsNothing);
      expect(find.text('Hızlı Teklif'), findsOneWidget);
      expect(find.text('Kalem Ekle'), findsOneWidget);

      final more = find.byKey(const ValueKey('quote_more_menu'));
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      for (final label in [
        'Şablondan Ekle',
        'Şablon Kaydet',
        'Toplu İskonto',
        'Yeni Ürün',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.tap(find.text('Toplu İskonto'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AlertDialog, 'Toplu İskonto'), findsOneWidget);
    });

    testWidgets('satır tutarı KDV hariç: 2 × 55 = 110 (KDV toplamda)', (
      tester,
    ) async {
      await pumpForm(tester);
      await tester.ensureVisible(productSearchField());
      await tester.enterText(productSearchField(), '1023');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hikvision · DS-2CD1023G2-LIUF'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Miktar'), '2');
      await tester.pumpAndSettle();
      expect(find.textContaining('Tutar: 110,00 USD'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('quote_show_vat_switch')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('quote_show_vat_switch')));
      await tester.pumpAndSettle();
      // KDV açılınca satır tutarı değişmez; KDV yalnız özette eklenir.
      expect(find.textContaining('Tutar: 110,00 USD'), findsOneWidget);
      expect(find.text('KDV (USD karşılığı)'), findsOneWidget);
    });

    testWidgets(
      'sistem geri: yalnız başlık yazılmışken bile (rebuild yokken) sorar',
      (tester) async {
        await pumpForm(tester);
        // Başlık alanı setState tetiklemez; PopScope.canPop anlık görüntüsüne
        // güvenilseydi bu çıkış sessizce veriyi kaybederdi.
        await tester.enterText(
          find.byKey(const ValueKey('quote_title_field')),
          'Sessiz değişiklik',
        );
        await tester.pump();

        await tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .maybePop();
        await tester.pumpAndSettle();

        expect(find.text('Kaydedilmemiş değişiklikler'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('quote_leave_stay')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('quote_title_field')), findsOneWidget);
      },
    );
  });

  group('TP-019F yerleşim', () {
    testWidgets('koşullar tek kartta ve kalemlerin altında', (tester) async {
      await pumpForm(tester);
      expect(find.text('Koşullar ve Notlar'), findsOneWidget);
      expect(find.text('Kapsam ve Ticari Koşullar'), findsNothing);
      expect(find.text('Ek Koşullar ve Notlar'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Teklif Kalemleri')).dy,
        lessThan(tester.getTopLeft(find.text('Koşullar ve Notlar')).dy),
      );
      for (final label in [
        'Teklif Açıklaması',
        'Teslimat Süresi',
        'Ödeme Koşulları',
        'Açıklamalar ve Koşullar',
        'Ek Notlar',
      ]) {
        expect(
          find.widgetWithText(TextFormField, label),
          findsOneWidget,
          reason: label,
        );
      }
    });
  });
}
