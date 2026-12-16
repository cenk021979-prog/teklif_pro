import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:printing/printing.dart';
import 'package:printing/src/interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/api_client.dart';
import 'package:teklif_pro/core/local_product_image_store.dart';
import 'package:teklif_pro/core/quote_calculation.dart';
import 'package:teklif_pro/core/selected_file.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/exchange_rate_snapshot.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/screens/quotes/quote_pdf_preview_screen.dart';
import 'package:teklif_pro/services/quote_document_service.dart';
import 'package:teklif_pro/services/quote_product_images.dart';

import 'quote_form_daily_flow_test.dart' show pumpForm;

final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FakeImageStore extends ProductImageStore {
  @override
  bool get supported => true;

  @override
  Future<SelectedFile?> pickImage() async => null;

  @override
  Future<String> saveBytes(String originalName, Uint8List bytes) async =>
      'local:$originalName';

  @override
  ImageProvider? providerFor(String? ref) =>
      ref != null && ref.startsWith('local:') ? MemoryImage(_pngBytes) : null;
}

class _FakeHttpAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> products;
  _FakeHttpAdapter(this.products);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(products),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Raster extends PdfRaster {
  _Raster() : super(1, 1, Uint8List(4));
  @override
  Future<Uint8List> toPng() async => _pngBytes;
}

class _FakePrinting extends PrintingPlatform {
  @override
  Future<PrintingInfo> info() async =>
      const PrintingInfo(canRaster: true, canPrint: true, canShare: true);

  @override
  Stream<PdfRaster> raster(
    Uint8List document,
    List<int>? pages,
    double dpi,
  ) async* {
    yield _Raster();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
    await Storage.saveLastUsdTry(
      jsonEncode(
        ExchangeRateSnapshot(
          baseCurrency: 'USD',
          quoteCurrency: 'TRY',
          rate: 35.0,
          rateDate: DateTime(2026, 12, 16),
          source: 'TCMB',
        ).toJson(),
      ),
    );
    await initializeDateFormatting('tr_TR');
    await QuoteDocumentService.buildQuotePdf(
      quote: Quote(
        id: 1,
        customerId: 1,
        title: 'Ön yükleme',
        subtotalUsd: 100,
        subtotal: 3500,
        vatTotalUsd: 20,
        vatTotal: 700,
        totalAmountUsd: 120,
        totalAmount: 4200,
        status: 'draft',
        pricesIncludeVat: true,
        createdAt: DateTime(2026, 12, 16),
        items: const [],
      ),
      customer: null,
      user: null,
    );
  });

  test('QuoteItem and QuoteCalculation preserve per-line showImage', () {
    final defaultItem = QuoteItem.fromJson({
      'description': 'DS-2CE10DF0T-PF',
      'quantity': 1,
      'unit_price_usd': 58,
      'unit_price': 2030,
      'vat_rate': 20,
      'total_price_usd': 69.6,
      'total_price': 2436,
    });
    final hiddenItem = QuoteItem.fromJson({
      'description': 'DS-2CE70DF0T-PF',
      'quantity': 2,
      'unit_price_usd': 58,
      'unit_price': 2030,
      'vat_rate': 20,
      'total_price_usd': 139.2,
      'total_price': 4872,
      'show_image': false,
    });

    expect(defaultItem.showImage, isTrue);
    expect(hiddenItem.showImage, isFalse);
    expect(defaultItem.toJson()['show_image'], isTrue);
    expect(hiddenItem.toJson()['show_image'], isFalse);

    final calc = QuoteCalculation.calculate(
      [defaultItem, hiddenItem],
      usdTry: 35,
      eurTry: 38,
    );
    expect(calc.items[0].showImage, isTrue);
    expect(calc.items[1].showImage, isFalse);
  });

  testWidgets('QuoteFormScreen toggles show_image per item on create and edit', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final flow = await pumpForm(
      tester,
      customers: const [Customer(id: 1, fullName: 'Güde Teknoloji Ltd. Şti.')],
    );

    // Firma seç
    await tester.tap(find.text('Firma seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Güde Teknoloji Ltd. Şti.').last);
    await tester.pumpAndSettle();

    // Teklif başlığı
    await tester.enterText(
      find.byKey(const ValueKey('quote_title_field')),
      'Kamera Teklifi',
    );

    // İlk kalem ürün seçimi (klavye -> miktar odağı da korunmalı)
    await tester.enterText(find.widgetWithText(TextField, 'Ürün ara').first, '1023');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('DS-2CD1023G2-LIUF').last);
    await tester.pumpAndSettle();

    // İkinci kalem ekle ve ürün seç
    await tester.tap(find.text('Kalem Ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Ürün ara').last, '7608');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('DS-7608NI-Q2/8P').last);
    await tester.pumpAndSettle();

    // İlk kalemde görseli gizle, ikinci kalem açık kalsın
    final chip0Finder = find.byKey(const ValueKey('quote_item_show_image_0'));
    final chip1Finder = find.byKey(const ValueKey('quote_item_show_image_1'));
    await tester.ensureVisible(chip0Finder);
    await tester.tap(chip0Finder);
    await tester.pumpAndSettle();

    expect(tester.widget<FilterChip>(chip0Finder).selected, isFalse);
    expect(tester.widget<FilterChip>(chip1Finder).selected, isTrue);

    // Kaydet ve giden payload'ı doğrula
    await tester.tap(find.byKey(const ValueKey('quote_submit_button')));
    await tester.pumpAndSettle();

    final submittedItems = flow.quotes.created!['items'] as List;
    expect(submittedItems, hasLength(2));
    expect((submittedItems[0] as Map)['show_image'], isFalse);
    expect((submittedItems[1] as Map)['show_image'], isTrue);

    // Düzenleme modunda mevcut show_image değerlerinin doğru bağlandığını kontrol et
    final existingQuote = Quote(
      id: 77,
      customerId: 1,
      quoteCode: 'GUDE2612151003R1',
      title: 'Kayıtlı Teklif',
      subtotalUsd: 100,
      subtotal: 3500,
      vatTotalUsd: 20,
      vatTotal: 700,
      totalAmountUsd: 120,
      totalAmount: 4200,
      exchangeRate: 35,
      status: 'draft',
      pricesIncludeVat: false,
      showVat: false,
      createdAt: DateTime(2026, 12, 15),
      items: const [
        QuoteItem(
          productCode: 'DS-2CE10DF0T-PF',
          description: '10DF0T Kamera',
          quantity: 1,
          unit: 'Adet',
          unitPriceUsd: 58,
          listPriceUsd: 58,
          unitPrice: 2030,
          vatRate: 20,
          totalPriceUsd: 69.6,
          totalPrice: 2436,
          showImage: false,
        ),
        QuoteItem(
          productCode: 'DS-7608NI-Q2/8P',
          description: 'NVR Kayıt Cihazı',
          quantity: 1,
          unit: 'Adet',
          unitPriceUsd: 185,
          listPriceUsd: 185,
          unitPrice: 6475,
          vatRate: 20,
          totalPriceUsd: 222,
          totalPrice: 7770,
          showImage: true,
        ),
      ],
    );

    await pumpForm(
      tester,
      customers: const [Customer(id: 1, fullName: 'Güde Teknoloji Ltd. Şti.')],
      quotes: [existingQuote],
      initial: '/quotes/77/edit',
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<FilterChip>(
        find.byKey(const ValueKey('quote_item_show_image_0')),
      ).selected,
      isFalse,
    );
    expect(
      tester.widget<FilterChip>(
        find.byKey(const ValueKey('quote_item_show_image_1')),
      ).selected,
      isTrue,
    );
  });

  testWidgets(
    'QuotePdfPreviewScreen initializes selected product images from item.showImage',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prevStore = ProductImageStore.current;
      final prevAdapter = ApiClient.instance.httpClientAdapter;
      final prevPrinting = PrintingPlatform.instance;
      ProductImageStore.current = _FakeImageStore();
      ApiClient.instance.httpClientAdapter = _FakeHttpAdapter([
        {
          'id': 1,
          'name': 'DS-2CE10DF0T-PF',
          'sku': 'v075|hikvision|ds-2ce10df0t-pf|abc123',
          'model_code': 'DS-2CE10DF0T-PF',
          'image_url': 'local:cam1.png',
          'list_price': 58.0,
          'price_currency': 'USD',
          'vat_rate': 20.0,
          'unit': 'Adet',
          'is_active': true,
          'created_at': '2026-01-01T12:00:00Z',
        },
        {
          'id': 2,
          'name': 'DS-2CE70DF0T-PF',
          'sku': 'v075|hikvision|ds-2ce70df0t-pf|def456',
          'model_code': 'DS-2CE70DF0T-PF',
          'image_url': 'local:cam2.png',
          'list_price': 58.0,
          'price_currency': 'USD',
          'vat_rate': 20.0,
          'unit': 'Adet',
          'is_active': true,
          'created_at': '2026-01-01T12:00:00Z',
        },
      ]);
      PrintingPlatform.instance = _FakePrinting();
      addTearDown(() {
        ProductImageStore.current = prevStore;
        ApiClient.instance.httpClientAdapter = prevAdapter;
        PrintingPlatform.instance = prevPrinting;
      });

      final quote = Quote(
        id: 88,
        customerId: 1,
        quoteCode: 'GUDE2612151003R1',
        title: 'Kamera Önizleme',
        subtotalUsd: 116,
        subtotal: 4060,
        vatTotalUsd: 23.2,
        vatTotal: 812,
        totalAmountUsd: 139.2,
        totalAmount: 4872,
        exchangeRate: 35,
        status: 'draft',
        pricesIncludeVat: false,
        showVat: false,
        createdAt: DateTime(2026, 12, 16),
        items: const [
          QuoteItem(
            productCode: 'DS-2CE10DF0T-PF',
            description: 'DS-2CE10DF0T-PF Bullet Kamera',
            quantity: 1,
            unit: 'Adet',
            unitPriceUsd: 58,
            unitPrice: 2030,
            vatRate: 20,
            totalPriceUsd: 69.6,
            totalPrice: 2436,
            showImage: true,
          ),
          QuoteItem(
            productCode: 'DS-2CE70DF0T-PF',
            description: 'DS-2CE70DF0T-PF Dome Kamera',
            quantity: 1,
            unit: 'Adet',
            unitPriceUsd: 58,
            unitPrice: 2030,
            vatRate: 20,
            totalPriceUsd: 69.6,
            totalPrice: 2436,
            showImage: false,
          ),
        ],
      );

      final loaded = await tester.runAsync(() => loadQuoteProductImages(quote));
      expect(loaded, hasLength(2), reason: 'Direct loadQuoteProductImages check');

      await tester.pumpWidget(
        MaterialApp(
          home: QuotePdfPreviewScreen(
            quote: quote,
            customer: null,
            user: null,
          ),
        ),
      );
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump(const Duration(milliseconds: 50));
        if (find.textContaining('Ürün görselleri').evaluate().isNotEmpty) break;
      }

      expect(find.text('Ürün görselleri (1/2)'), findsOneWidget);
    },
  );
}
