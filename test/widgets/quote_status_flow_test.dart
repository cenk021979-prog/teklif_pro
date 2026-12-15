import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/quote_calculation.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/exchange_rate_snapshot.dart';
import 'package:teklif_pro/models/invoice.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/invoice_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/quote_provider.dart';
import 'package:teklif_pro/screens/quotes/quote_detail_screen.dart';
import 'package:teklif_pro/screens/quotes/quote_form_screen.dart';
import 'package:teklif_pro/screens/quotes/quotes_screen.dart';
import 'package:teklif_pro/services/quote_document_service.dart';

class _Customers extends CustomerProvider {
  final list = <Customer>[const Customer(id: 1, fullName: 'Deniz Lojistik')];
  @override
  List<Customer> get items => list;
  @override
  Future<void> load() async {}
  @override
  Future<Customer> create(Map<String, dynamic> data) async {
    final c = Customer(id: 2, fullName: data['full_name'] as String);
    list.insert(0, c);
    notifyListeners();
    return c;
  }
}

class _Products extends ProductProvider {
  final list = [
    Product.fromJson({
      'id': 1,
      'name': 'DS-2CD1023G2-LIUF',
      'model_code': 'DS-2CD1023G2-LIUF',
      'sku': 'v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8',
      'brand': 'Hikvision',
      'display_name': '2MP Fixed Bullet Network Kamera',
      'list_price': 55,
      'price_currency': 'USD',
      'vat_rate': 20,
      'unit': 'Adet',
      'created_at': '2026-01-01T12:00:00Z',
    }),
  ];
  @override
  List<Product> get items => list;
  @override
  Future<void> load() async {}
}

class _Invoices extends InvoiceProvider {
  @override
  List<Invoice> get items => const [];
  @override
  Future<void> load() async {}
}

/// Backend kurallarının küçük bir taklidi: create → R0 taslak, gönderilmiş
/// teklif düzenlenince R(n+1) taslak, durum geçişleri.
class _Quotes extends QuoteProvider {
  final list = <Quote>[];
  final statusCalls = <(int, String)>[];
  final payloads = <Map<String, dynamic>>[];

  @override
  Quote? get lastSavedQuote => list.isEmpty ? null : list.first;

  @override
  List<Quote> get items => list;
  @override
  Future<void> load() async {}
  @override
  Future<List<Quote>> loadRevisions(int id) async => const [];

  Quote _fromPayload(
    Map<String, dynamic> data, {
    required int id,
    required int revision,
    int? rootId,
  }) {
    final rows = (data['items'] as List).cast<Map<String, dynamic>>();
    final rate = (data['exchange_rate'] as num).toDouble();
    final calc = QuoteCalculation.calculate(
      [
        for (final r in rows)
          QuoteItem(
            productCode: r['product_code'] as String?,
            description: r['description'] as String,
            quantity: (r['quantity'] as num).toDouble(),
            unit: r['unit'] as String,
            priceCurrency: r['price_currency'] as String,
            sourceListPrice: (r['source_list_price'] as num).toDouble(),
            discountRate: (r['discount_rate'] as num).toDouble(),
            vatRate: (r['vat_rate'] as num).toDouble(),
            unitPriceUsd: 0,
            unitPrice: 0,
            totalPriceUsd: 0,
            totalPrice: 0,
          ),
      ],
      usdTry: rate,
      eurTry: 0,
    );
    return Quote(
      id: id,
      customerId: data['customer_id'] as int,
      quoteCode: 'TK-500-R$revision',
      revisionNumber: revision,
      rootQuoteId: rootId,
      parentQuoteId: rootId,
      title: data['title'] as String,
      customerCompanyName: data['customer_company_name'] as String?,
      subtotalUsd: calc.subtotalUsd,
      subtotal: calc.subtotalTry,
      vatTotalUsd: calc.vatUsd,
      vatTotal: calc.vatTry,
      totalAmountUsd: calc.totalUsd,
      totalAmount: calc.totalTry,
      exchangeRate: rate,
      exchangeRateDate: DateTime(2026, 9, 29),
      exchangeRateSource: 'TCMB',
      status: 'draft',
      pricesIncludeVat: data['prices_include_vat'] as bool,
      showVat: data['show_vat'] as bool,
      createdAt: DateTime(2026, 9, 29),
      items: calc.items,
    );
  }

  @override
  Future<Quote?> create(Map<String, dynamic> data) async {
    payloads.add(data);
    list.insert(0, _fromPayload(data, id: 500, revision: 0));
    notifyListeners();
    return list.first;
  }

  @override
  Future<Quote?> update(int id, Map<String, dynamic> data) async {
    payloads.add(data);
    final source = list.firstWhere((q) => q.id == id);
    final root = source.rootQuoteId ?? source.id;
    final next = list.where((q) => (q.rootQuoteId ?? q.id) == root).length;
    list.insert(
      0,
      _fromPayload(data, id: 500 + next, revision: next, rootId: root),
    );
    notifyListeners();
    return list.first;
  }

  @override
  Future<void> updateStatus(int id, String status) async {
    statusCalls.add((id, status));
    final i = list.indexWhere((q) => q.id == id);
    final q = list[i];
    list[i] = Quote(
      id: q.id,
      customerId: q.customerId,
      quoteCode: q.quoteCode,
      revisionNumber: q.revisionNumber,
      rootQuoteId: q.rootQuoteId,
      parentQuoteId: q.parentQuoteId,
      title: q.title,
      customerCompanyName: q.customerCompanyName,
      subtotalUsd: q.subtotalUsd,
      subtotal: q.subtotal,
      vatTotalUsd: q.vatTotalUsd,
      vatTotal: q.vatTotal,
      totalAmountUsd: q.totalAmountUsd,
      totalAmount: q.totalAmount,
      exchangeRate: q.exchangeRate,
      exchangeRateDate: q.exchangeRateDate,
      exchangeRateSource: q.exchangeRateSource,
      status: status,
      pricesIncludeVat: q.pricesIncludeVat,
      showVat: q.showVat,
      createdAt: q.createdAt,
      items: q.items,
    );
    notifyListeners();
  }
}

Future<({_Quotes quotes, GoRouter router})> pumpApp(
  WidgetTester tester, {
  String initial = '/quotes/new',
  List<Quote> quotes = const [],
}) async {
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final quoteProvider = _Quotes()..list.addAll(quotes);
  final auth = AuthProvider();
  addTearDown(auth.dispose);
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/quotes',
        builder: (_, _) => const QuotesScreen(),
      ),
      GoRoute(path: '/quotes/new', builder: (_, _) => const QuoteFormScreen()),
      GoRoute(
        path: '/quotes/:id',
        builder: (_, s) =>
            QuoteDetailScreen(quoteId: int.parse(s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/quotes/:id/edit',
        builder: (_, s) =>
            QuoteFormScreen(quoteId: int.parse(s.pathParameters['id']!)),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<CustomerProvider>(create: (_) => _Customers()),
        ChangeNotifierProvider<ProductProvider>(create: (_) => _Products()),
        ChangeNotifierProvider<QuoteProvider>.value(value: quoteProvider),
        ChangeNotifierProvider<InvoiceProvider>(create: (_) => _Invoices()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (quotes: quoteProvider, router: router);
}

Quote draftQuote({String status = 'draft', int id = 700}) => Quote(
  id: id,
  customerId: 1,
  quoteCode: 'TK-700-R0',
  title: 'Durum Testi',
  subtotalUsd: 100,
  subtotal: 4000,
  vatTotalUsd: 20,
  vatTotal: 800,
  totalAmountUsd: 120,
  totalAmount: 4800,
  exchangeRate: 40,
  status: status,
  pricesIncludeVat: false,
  showVat: false,
  createdAt: DateTime(2026, 9, 29),
  items: const [],
);

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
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
          rate: 40.0,
          rateDate: DateTime(2026, 9, 29),
          source: 'TCMB',
        ).toJson(),
      ),
    );
  });

  testWidgets('Teklifler önce güncel sürümü seçer, geçmişe detaydan geçilir',
      (tester) async {
    Quote revision(int id, int number, String status, {bool active = true}) =>
        Quote.fromJson({
          'id': id,
          'customer_id': 1,
          'root_quote_id': number == 0 ? null : 700,
          'revision_number': number,
          'quote_code': 'TK-700-R$number',
          'title': 'Depo $number',
          'status': status,
          'is_active': active,
          'created_at': '2026-12-15T08:00:00',
          'items': [],
        });
    final app = await pumpApp(tester, initial: '/quotes', quotes: [
      revision(701, 1, 'sent'),
      revision(710, 10, 'draft'),
      revision(700, 0, 'draft'),
      revision(711, 11, 'draft', active: false),
      draftQuote(id: 820),
    ]);
    expect(find.text('Teklifler (2)'), findsOneWidget);
    expect(find.text('Depo 10'), findsOneWidget);
    expect(find.text('Depo 1'), findsNothing);
    expect(app.quotes.currentQuotes.map((q) => q.id), [710, 820]);
    await tester.enterText(find.byType(TextField).first, 'Eski depo');
    await tester.pumpAndSettle();
    expect(find.text('Teklifler (0)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Gönderildi').first);
    expect(find.text('Teklifler (0)'), findsOneWidget);
    await tapVisible(tester, find.text('Tümü').first);
    await tapVisible(tester, find.text('Depo 10'));
    expect(find.text('R10 (Güncel)'), findsOneWidget);
    await tapVisible(tester, find.text('R1'));
    expect(find.text('R1 (Geçmiş)'), findsOneWidget);
    expect(find.byType(QuoteFormScreen), findsNothing);
    await tapVisible(tester, find.text('R10'));
    expect(find.text('R10 (Güncel)'), findsOneWidget);
  });

  group('TP-018D durum ve temizlik', () {
    testWidgets('taslakta yalnız "Gönderildi"; mail ve fatura yok', (
      tester,
    ) async {
      await pumpApp(tester, initial: '/quotes/700', quotes: [draftQuote()]);
      expect(find.byKey(const ValueKey('quote_status_sent')), findsOneWidget);
      expect(find.byKey(const ValueKey('quote_status_accepted')), findsNothing);
      expect(find.text('Mail'), findsNothing);
      expect(find.text('Fatura'), findsNothing);

      await tester.tap(find.byTooltip('Teklif işlemleri'));
      await tester.pumpAndSettle();
      expect(find.text('Mail Gönder'), findsNothing);
      expect(find.text('Fatura Oluştur'), findsNothing);
      expect(find.text('Gönderildi'), findsWidgets);
    });

    testWidgets(
      'Gönderildi → Kabul (onaylı); kabulden sonra fatura görünür, revizyon kapanır',
      (tester) async {
        final app = await pumpApp(
          tester,
          initial: '/quotes/700',
          quotes: [draftQuote()],
        );
        await tapVisible(
          tester,
          find.byKey(const ValueKey('quote_status_sent')),
        );
        expect(app.quotes.statusCalls.last, (700, 'sent'));
        expect(find.text('Yeni Revizyon'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('quote_status_accepted')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('quote_status_rejected')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('quote_status_expired')),
          findsOneWidget,
        );

        // Vazgeç: durum değişmez.
        await tapVisible(
          tester,
          find.byKey(const ValueKey('quote_status_accepted')),
        );
        await tester.tap(find.text('Vazgeç'));
        await tester.pumpAndSettle();
        expect(app.quotes.statusCalls, hasLength(1));

        await tapVisible(
          tester,
          find.byKey(const ValueKey('quote_status_accepted')),
        );
        expect(find.textContaining('artık değiştirilemez'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('quote_status_confirm')));
        await tester.pumpAndSettle();

        expect(app.quotes.statusCalls.last, (700, 'accepted'));
        expect(find.text('Fatura'), findsOneWidget);
        expect(find.text('Yeni Revizyon'), findsNothing);
        expect(
          find.byKey(const ValueKey('quote_status_rejected')),
          findsNothing,
        );
      },
    );

    testWidgets('geçmiş revizyonda durum işlemi sunulmaz', (tester) async {
      final r0 = draftQuote(status: 'sent');
      final r1 = Quote(
        id: 701,
        customerId: 1,
        quoteCode: 'TK-700-R1',
        revisionNumber: 1,
        rootQuoteId: 700,
        parentQuoteId: 700,
        title: 'Durum Testi',
        subtotalUsd: 100,
        subtotal: 4000,
        vatTotalUsd: 20,
        vatTotal: 800,
        totalAmountUsd: 120,
        totalAmount: 4800,
        status: 'draft',
        pricesIncludeVat: false,
        createdAt: DateTime(2026, 9, 30),
        items: const [],
      );
      await pumpApp(tester, initial: '/quotes/700', quotes: [r1, r0]);
      expect(find.text('R0 (Geçmiş)'), findsOneWidget);
      expect(find.byKey(const ValueKey('quote_status_accepted')), findsNothing);
    });

    testWidgets('formda durum menüsü yok; kayıt isteği durum göndermez', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(
        find.widgetWithText(DropdownButtonFormField<String>, 'Durum'),
        findsNothing,
      );
      expect(find.text('Teklif Başlığı'), findsOneWidget);
    });
  });

  testWidgets(
    'uçtan uca: müşteri ekle → ürün ara/ekle → miktar/fiyat → KDV aç → kaydet → PDF → Gönderildi → Yeni Revizyon → Kabul',
    (tester) async {
      final app = await pumpApp(tester);

      // Müşteri: formdan çıkmadan yeni firma
      await tapVisible(
        tester,
        find.byKey(const ValueKey('quote_new_customer_button')),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Firma Adı'),
        'Ankara Otomasyon',
      );
      await tester.tap(find.byKey(const ValueKey('quick_customer_save')));
      await tester.pumpAndSettle();

      // Ürün ara → Enter
      final search = find.widgetWithText(TextField, 'Ürün ara');
      await tester.ensureVisible(search);
      await tester.pumpAndSettle();
      await tester.enterText(search, '1023');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      // Miktar / fiyat (imleç zaten miktarda)
      await tester.enterText(find.widgetWithText(TextFormField, 'Miktar'), '4');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Liste Fiyatı (USD)'),
        '50',
      );
      await tester.pumpAndSettle();

      // KDV aç
      await tapVisible(
        tester,
        find.byKey(const ValueKey('quote_show_vat_switch')),
      );
      expect(find.text('KDV: Açık'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('quote_title_field')),
        'Kamera Teklifi',
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('quote_submit_button')),
      );

      // TP-018E: kayıt → doğrudan teklif detayı (PDF ve durum bir adım ötede).
      expect(find.byType(QuotesScreen), findsNothing);
      expect(find.byKey(const ValueKey('quote_status_sent')), findsOneWidget);
      final created = app.quotes.payloads.single;
      expect(created['customer_id'], 2);
      expect(created['show_vat'], isTrue);
      expect(created['prices_include_vat'], isTrue);
      expect(created.containsKey('status'), isFalse);
      final line = (created['items'] as List).single as Map;
      expect(line['product_code'], 'DS-2CD1023G2-LIUF');
      expect(line['quantity'], 4);
      expect(line['source_list_price'], 50);

      // Kaydedilen teklif: 4 × 50 USD = 200 net, KDV 40, toplam 240 USD
      final r0 = app.quotes.list.single;
      expect(r0.customerTotalUsd, 240);
      expect(
        QuoteDocumentService.conditionTexts(r0).first,
        'Fiyatlara KDV dahildir.',
      );
      final pdf = await tester.runAsync(
        () => QuoteDocumentService.buildQuotePdf(
          quote: r0,
          customer: null,
          user: null,
        ),
      );
      expect(String.fromCharCodes(pdf!.take(4)), '%PDF');

      // Detay (kayıttan sonra zaten buradayız): Gönderildi
      await tapVisible(tester, find.byKey(const ValueKey('quote_status_sent')));
      expect(app.quotes.statusCalls.last, (500, 'sent'));
      // Durum bildirimi (SnackBar) kapanana kadar bekle.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Yeni Revizyon → miktarı değiştir → kaydet → R1
      await tapVisible(tester, find.text('Yeni Revizyon'));
      expect(find.text('Teklifi Güncelle'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'Miktar'), '5');
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('quote_submit_button')),
      );
      final r1 = app.quotes.list.first;
      expect(r1.revisionNumber, 1);
      expect(r1.status, 'draft');
      expect(app.quotes.list.last.status, 'sent'); // R0 korunur

      // R1: Gönderildi → Kabul
      app.router.go('/quotes/${r1.id}');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('quote_status_sent')));
      await tapVisible(
        tester,
        find.byKey(const ValueKey('quote_status_accepted')),
      );
      await tester.tap(find.byKey(const ValueKey('quote_status_confirm')));
      await tester.pumpAndSettle();
      expect(app.quotes.statusCalls.last, (r1.id, 'accepted'));
      expect(find.text('Fatura'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
