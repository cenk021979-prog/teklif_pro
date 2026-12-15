import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/quote_calculation.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/models/quote_template.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/quote_provider.dart';
import 'package:teklif_pro/screens/quotes/quote_form_screen.dart';
import 'package:teklif_pro/services/pdf/quote_pdf_style.dart';
import 'package:teklif_pro/services/quote_document_service.dart';

QuoteItem native(
  String currency,
  double list,
  double quantity,
  double discount,
) => QuoteItem(
  description: '$currency ürün',
  priceCurrency: currency,
  quantity: quantity,
  unit: 'Adet',
  sourceListPrice: list,
  discountRate: discount,
  unitPriceUsd: 0,
  unitPrice: 0,
  vatRate: 20,
  totalPriceUsd: 0,
  totalPrice: 0,
);

Quote mixedQuote() {
  final c = QuoteCalculation.calculate(
    [
      native('USD', 100, 2, 10),
      native('EUR', 200, 3, 25),
      native('TRY', 1000, 1, 0),
    ],
    usdTry: 40,
    eurTry: 50,
  );
  return Quote(
    id: 1,
    customerId: 1,
    title: 'Döviz teklifi',
    subtotalUsd: c.subtotalUsd,
    subtotal: c.subtotalTry,
    vatTotalUsd: c.vatUsd,
    vatTotal: c.vatTry,
    totalAmountUsd: c.totalUsd,
    totalAmount: c.totalTry,
    exchangeRate: 40,
    exchangeRateDate: DateTime(2026, 9, 18),
    exchangeRateSource: 'Kayıtlı test kuru',
    eurExchangeRate: 50,
    eurExchangeRateDate: DateTime(2026, 9, 18),
    eurExchangeRateSource: 'Kayıtlı EUR kuru',
    status: 'draft',
    pricesIncludeVat: true,
    createdAt: DateTime(2026),
    items: c.items,
  );
}

class _Customers extends CustomerProvider {
  @override
  List<Customer> get items => [const Customer(id: 1, fullName: 'Test firma')];
}

class _Products extends ProductProvider {
  @override
  Future<void> load() async {}
}

class _Quotes extends QuoteProvider {
  Map<String, dynamic>? saved;
  @override
  List<Quote> get items => [mixedQuote()];
  @override
  Future<Quote?> update(int id, Map<String, dynamic> data) async {
    saved = data;
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test(
    'native currency totals and converted totals agree with backend fixture',
    () {
      final quote = mixedQuote();
      expect(quote.totalAmount, 36840);
      expect(quote.totalAmountUsd, 921);
      expect(quote.nativeTotals, {'USD': 216, 'EUR': 540, 'TRY': 1200});
      expect(quote.items[1].nativeUnitPrice, 150);
      expect(quote.items[1].unitPriceUsd, 187.5);
      final row = QuoteTemplateRow.fromQuoteItem(quote.items[1]);
      expect(row.toJson()['price_currency'], 'EUR');
      expect(row.toJson()['source_list_price'], 200);
    },
  );

  test('legacy USD JSON keeps original amounts', () {
    final item = QuoteItem.fromJson({
      'description': 'Eski kayıt',
      'quantity': 2,
      'unit_price_usd': 100,
      'total_price_usd': 240,
    });
    expect(item.priceCurrency, 'USD');
    expect(item.nativeUnitPrice, 100);
    expect(item.nativeTotalPrice, 240);
  });

  for (final style in QuotePdfStyle.values) {
    test('mixed currency PDF renders ${style.name}', () async {
      final bytes = await QuoteDocumentService.buildQuotePdf(
        quote: mixedQuote(),
        customer: null,
        user: null,
        style: style,
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  }

  for (final width in [390.0, 1200.0]) {
    testWidgets('edit preserves native prices and rate snapshots at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final quotes = _Quotes();
      final router = GoRouter(
        initialLocation: '/edit',
        routes: [
          GoRoute(
            path: '/edit',
            builder: (_, _) => const QuoteFormScreen(quoteId: 1),
          ),
          GoRoute(
            path: '/quotes',
            builder: (_, _) => const Scaffold(body: Text('Kaydedildi')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CustomerProvider>(
              create: (_) => _Customers(),
            ),
            ChangeNotifierProvider<ProductProvider>(create: (_) => _Products()),
            ChangeNotifierProvider<QuoteProvider>.value(value: quotes),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Liste Fiyatı (EUR)'), findsOneWidget);
      expect(find.text('EUR kalemleri (KDV hariç)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Teklifi Güncelle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Teklifi Güncelle'));
      await tester.pumpAndSettle();
      expect(quotes.saved, isNotNull);
      expect(quotes.saved!['eur_exchange_rate'], 50);
      expect(quotes.saved!['eur_exchange_rate_source'], 'Kayıtlı EUR kuru');
      final rows = quotes.saved!['items'] as List;
      expect(rows[1]['price_currency'], 'EUR');
      expect(rows[1]['source_list_price'], 200);
      expect(rows[1]['source_unit_price'], 150);
      expect(find.text('Kaydedildi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      quotes.dispose();
    });
  }
}
