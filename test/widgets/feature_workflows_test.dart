import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/api_client.dart';
import 'package:teklif_pro/models/quick_quote.dart';
import 'package:teklif_pro/models/quote_template.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/screens/accounting/accounting_screen.dart';
import 'package:teklif_pro/screens/projects/projects_screen.dart';
import 'package:teklif_pro/screens/quotes/quote_comparison_screen.dart';
import 'package:teklif_pro/screens/quotes/widgets/saved_quote_templates_dialog.dart';
import 'package:teklif_pro/services/quote_template_service.dart';

class _Templates extends QuoteTemplateService {
  @override
  Future<List<SavedQuoteTemplate>> list() async => [
    SavedQuoteTemplate(
      id: 1,
      title: 'Kamera şablonu',
      updatedAt: DateTime(2026),
      rows: const [],
    ),
  ];
  @override
  Future<SavedQuoteTemplatePreview> preview(int id) async =>
      const SavedQuoteTemplatePreview(
        draft: QuickQuoteDraft(
          title: 'Kamera şablonu',
          items: [
            QuickQuoteDraftItem(
              productCode: 'CAM-1',
              description: 'Kamera',
              quantity: 3,
              unit: 'Adet',
              unitPriceUsd: 90,
              listPriceUsd: 100,
              discountRate: 10,
              vatRate: 20,
            ),
          ],
        ),
        warnings: ['Güncel fiyatları inceleyin'],
        priceSources: ['catalog'],
      );
}

void main() {
  testWidgets('price comparison aligns saved SKU prices and separates currencies', (tester) async {
    final quotes = [
      {
        'id': 1,
        'customer_id': 1,
        'customer_company_name': 'Firma A',
        'title': 'Teklif 1',
        'quote_code': 'Q1',
        'status': 'draft',
        'total_amount': 9696,
        'created_at': '2026-09-20T00:00:00Z',
        'items': [
          {
            'description': 'Kamera',
            'product_code': 'CAM-1',
            'quantity': 2,
            'unit': 'Adet',
            'price_currency': 'USD',
            'unit_price_usd': 101,
            'list_price_usd': 101,
            'discount_rate': 0,
            'total_price_usd': 242.4,
            'total_price': 9696,
          },
        ],
      },
      {
        'id': 2,
        'customer_id': 1,
        'customer_company_name': 'Firma B',
        'title': 'Teklif 2',
        'quote_code': 'Q2',
        'status': 'sent',
        'total_amount': 12240,
        'created_at': '2026-09-21T00:00:00Z',
        'items': [
          {
            'description': 'Kamera',
            'product_code': 'CAM-1',
            'quantity': 2,
            'unit': 'Adet',
            'price_currency': 'EUR',
            'source_list_price': 120,
            'source_unit_price': 102,
            'source_total_price': 244.8,
            'unit_price_usd': 110,
            'list_price_usd': 130,
            'discount_rate': 15,
            'total_price_usd': 264,
            'total_price': 12240,
          },
        ],
      },
      {
        'id': 3,
        'customer_id': 1,
        'customer_company_name': 'Proje Firması',
        'title': 'Proje Teklifi',
        'quote_code': 'Q3',
        'status': 'draft',
        'total_amount': 5000,
        'created_at': '2026-09-22T00:00:00Z',
        'items': [],
      },
    ];
    final projects = [
      {
        'id': 10,
        'customer_id': 1,
        'customer_company_name': 'Proje Firması',
        'title': 'Villa Projesi',
        'status': 'draft',
        'is_active': true,
        'total_amount_usd': 120,
        'total_amount': 5000,
        'included_quote_count': 1,
        'excluded_quote_count': 0,
        'missing_exchange_rate_count': 0,
        'totals_note': '',
        'sections': [
          {
            'quote_id': 3,
            'section_title': 'Bölüm 1',
            'sort_order': 1,
            'quote_code': 'Q3',
            'quote_title': 'Proje Teklifi',
            'quote_status': 'draft',
            'included_in_totals': true,
            'total_amount_usd': 120,
            'total_amount': 5000,
            'has_exchange_rate': true,
          },
        ],
      },
    ];
    final interceptor = InterceptorsWrapper(
      onRequest: (options, handler) => handler.resolve(
        Response(
          requestOptions: options,
          statusCode: 200,
          data: options.path == '/quotes/'
              ? quotes
              : options.path == '/projects/'
                  ? projects
                  : [],
        ),
      ),
    );
    ApiClient.instance.interceptors.add(interceptor);
    addTearDown(() => ApiClient.instance.interceptors.remove(interceptor));
    await tester.pumpWidget(const MaterialApp(home: QuoteComparisonScreen()));
    await tester.pumpAndSettle();
    // Project quote Q3 is hidden by default until switch is enabled
    expect(find.textContaining('Q3 · Proje Teklifi'), findsNothing);
    expect(find.text('En az iki teklif seçin.'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('En az iki teklif seçin.'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile).last);
    await tester.pumpAndSettle();
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.textContaining('Net birim: 101 USD'), findsOneWidget);
    expect(find.textContaining('Net birim: 102 EUR'), findsOneWidget);
    expect(find.textContaining('%15 iskonto'), findsOneWidget);
    expect(find.textContaining('Genel Toplam (KDV dahil)'), findsOneWidget);
    expect(find.textContaining('Döviz: 242,4 USD'), findsOneWidget);
    expect(find.textContaining('Döviz: 244,8 EUR'), findsOneWidget);
    expect(find.textContaining('TL karşılığı: 9.696 TRY'), findsOneWidget);
    expect(find.textContaining('TL karşılığı: 12.240 TRY'), findsOneWidget);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.textContaining('Q3 · Proje Teklifi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'saved template preview retains code/list price/discount before adding',
    (tester) async {
      QuickQuoteDraft? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showSavedQuoteTemplatesDialog(
                    context,
                    service: _Templates(),
                  );
                },
                child: const Text('Şablon aç'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Şablon aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamera şablonu'));
      await tester.pumpAndSettle();
      expect(find.text('Güncel fiyatları inceleyin'), findsOneWidget);
      expect(result, isNull);
      await tester.tap(find.text('Satırları Ekle'));
      await tester.pumpAndSettle();
      expect(result!.items.single.productCode, 'CAM-1');
      expect(result!.items.single.listPriceUsd, 100);
      expect(result!.items.single.discountRate, 10);
      expect(result!.items.single.unitPriceUsd, 90);
    },
  );

  testWidgets('accounting tabs and payment dialog work on a small viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic>? payment;
    final interceptor = InterceptorsWrapper(
      onRequest: (options, handler) {
        Object data = [];
        if (options.path == '/customers/') {
          data = [
            {'id': 1, 'company_name': 'Test Firma'},
          ];
        }
        if (options.path == '/accounting/payments') {
          payment = Map<String, dynamic>.from(options.data);
          data = {};
        }
        handler.resolve(
          Response(requestOptions: options, statusCode: 200, data: data),
        );
      },
    );
    ApiClient.instance.interceptors.add(interceptor);
    addTearDown(() => ApiClient.instance.interceptors.remove(interceptor));
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: const MaterialApp(home: AccountingScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Firma Bakiyeleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Firma Bakiyeleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tahsilat Gir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Firma').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tutar'),
      '25,50',
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(payment!['customer_id'], 1);
    expect(payment!['amount'], 25.5);
    expect(payment!['currency'], 'USD');
    expect(payment!['idempotency_key'], hasLength(36));
    expect(tester.takeException(), isNull);
  });

  testWidgets('projects display empty state and validate new-project input', (
    tester,
  ) async {
    final interceptor = InterceptorsWrapper(
      onRequest: (options, handler) => handler.resolve(
        Response(
          requestOptions: options,
          statusCode: 200,
          data: options.path == '/customers/'
              ? [
                  {'id': 1, 'company_name': 'Test Firma'},
                ]
              : [],
        ),
      ),
    );
    ApiClient.instance.interceptors.add(interceptor);
    addTearDown(() => ApiClient.instance.interceptors.remove(interceptor));
    await tester.pumpWidget(const MaterialApp(home: ProjectsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Henüz proje yok'), findsOneWidget);
    await tester.tap(find.text('Yeni Proje'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('Müşteri seçin'), findsOneWidget);
    expect(find.text('Proje adı girin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
