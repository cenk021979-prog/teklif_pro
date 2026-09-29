// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/services/pdf/quote_pdf_style.dart';
import 'package:teklif_pro/services/quote_document_service.dart';
import 'package:teklif_pro/services/quote_excel_service.dart';

/// Backend'in kanonik çıktısı gibi: net + KDV + brüt ayrı ayrı hesaplanmış.
/// Satırlar TRY: net 1.000 TL (%20) ve net 500 TL (%10).
Quote vatQuote({required bool vatOn, bool secondLine = false}) {
  final items = <QuoteItem>[
    const QuoteItem(
      productCode: 'CAM-1',
      description: 'Kamera',
      quantity: 1,
      unit: 'Adet',
      priceCurrency: 'TRY',
      sourceListPrice: 1000,
      sourceUnitPrice: 1000,
      sourceTotalPrice: 1200,
      unitPriceUsd: 25,
      unitPrice: 1000,
      vatRate: 20,
      totalPriceUsd: 30,
      totalPrice: 1200,
    ),
    if (secondLine)
      const QuoteItem(
        productCode: 'SRV-1',
        description: 'Montaj',
        quantity: 2,
        unit: 'Saat',
        priceCurrency: 'TRY',
        sourceListPrice: 250,
        sourceUnitPrice: 250,
        sourceTotalPrice: 550,
        unitPriceUsd: 6.25,
        unitPrice: 250,
        vatRate: 10,
        totalPriceUsd: 13.75,
        totalPrice: 550,
      ),
  ];
  final net = secondLine ? 1500.0 : 1000.0;
  final vat = secondLine ? 250.0 : 200.0;
  return Quote(
    id: 9,
    customerId: 1,
    quoteCode: 'TK-9',
    title: 'KDV Testi',
    customerCompanyName: 'Test A.Ş.',
    subtotalUsd: net / 40,
    subtotal: net,
    vatTotalUsd: vat / 40,
    vatTotal: vat,
    totalAmountUsd: (net + vat) / 40,
    totalAmount: net + vat,
    exchangeRate: 40,
    status: 'draft',
    pricesIncludeVat: vatOn,
    showVat: vatOn,
    createdAt: DateTime(2026, 9, 29),
    items: items,
  );
}

Map<String, double> entryMap(Quote quote) => {
  for (final e in QuoteDocumentService.summaryEntries(
    quote,
    showVat: quote.vatIncluded,
  ))
    e.label: e.value,
};

String excelSheet(Quote quote) {
  final bytes = QuoteExcelService.buildQuoteXlsx(
    quote: quote,
    customer: null,
    user: null,
  );
  final archive = ZipDecoder().decodeBytes(bytes);
  return utf8.decode(
    archive.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => initializeDateFormatting('tr_TR'));

  group('KDV KAPALI (varsayılan)', () {
    final quote = vatQuote(vatOn: false);

    test('KDV toplama eklenmez; genel toplam net 1.000 TL', () {
      expect(quote.vatIncluded, isFalse);
      expect(quote.customerTotal, 1000);
      final entries = entryMap(quote);
      expect(entries['Genel Toplam (TL)'], 1000);
      expect(entries.keys.any((l) => l.contains('KDV')), isFalse);
      expect(quote.items.single.netLineTotal, 1000);
      expect(quote.items.single.nativeNetLineTotal, 1000);
    });

    test('belge metni "Fiyatlar KDV hariçtir." ve "dahildir" içermez', () {
      final texts = QuoteDocumentService.conditionTexts(quote);
      expect(texts, contains('Fiyatlar KDV hariçtir.'));
      expect(texts.any((t) => t.contains('dahildir')), isFalse);
    });

    test('Excel: net toplam ve "KDV hariçtir" metni', () {
      final xml = excelSheet(quote);
      expect(xml, contains('Fiyatlar KDV hariçtir.'));
      expect(xml, isNot(contains('dahildir')));
      expect(xml, contains('<v>1000.0</v>'));
      expect(xml, isNot(contains('<v>1200.0</v>')));
    });
  });

  group('KDV AÇIK', () {
    final quote = vatQuote(vatOn: true);

    test('net 1.000 + KDV 200 = genel toplam 1.200 TL (KDV bir kez)', () {
      expect(quote.customerTotal, 1200);
      final entries = entryMap(quote);
      expect(entries['Ara Toplam (TL)'], 1000);
      expect(entries['Toplam KDV (TL)'], 200);
      expect(entries['Genel Toplam (TL)'], 1200);
      expect(
        entries['Genel Toplam (TL)'],
        entries['Ara Toplam (TL)']! + entries['Toplam KDV (TL)']!,
      );
    });

    test('belge metni "Fiyatlara KDV dahildir" ve "hariçtir" içermez', () {
      final texts = QuoteDocumentService.conditionTexts(quote);
      expect(texts.first, startsWith('Fiyatlara KDV dahildir'));
      expect(texts.any((t) => t.contains('hariçtir')), isFalse);
    });

    test('Excel: brüt toplam ve "KDV dahildir" metni', () {
      final xml = excelSheet(quote);
      expect(xml, contains('Fiyatlara KDV dahildir'));
      expect(xml, isNot(contains('hariçtir')));
      expect(xml, contains('<v>1200.0</v>'));
    });
  });

  test(
    'satır bazında farklı KDV oranları: açıkta net+KDV, kapalıda yalnız net',
    () {
      final on = entryMap(vatQuote(vatOn: true, secondLine: true));
      final off = entryMap(vatQuote(vatOn: false, secondLine: true));
      expect(on['Ara Toplam (TL)'], 1500);
      expect(on['Toplam KDV (TL)'], 250); // 200 (%20) + 50 (%10)
      expect(on['Genel Toplam (TL)'], 1750);
      expect(off['Genel Toplam (TL)'], 1500);
      // Satır tutarı her iki modda da net: 2 Saat × 250 = 500 (KDV toplamda).
      for (final vatOn in [true, false]) {
        final montaj = vatQuote(vatOn: vatOn, secondLine: true).items[1];
        expect(montaj.netLineTotal, closeTo(500, 1e-9), reason: 'vatOn=$vatOn');
        expect(montaj.nativeNetLineTotal, closeTo(500, 1e-9));
      }
    },
  );

  test('hiçbir modda iki KDV cümlesi aynı belgede bulunmaz', () {
    for (final vatOn in [true, false]) {
      final texts = QuoteDocumentService.conditionTexts(
        vatQuote(vatOn: vatOn),
      ).join(' ');
      final hasIncluded = texts.contains('dahildir');
      final hasExcluded = texts.contains('hariçtir');
      expect(hasIncluded != hasExcluded, isTrue, reason: 'vatOn=$vatOn');
    }
  });

  test('legacy: prices_include_vat tek başına belgeyi değiştirmez', () {
    // Eski kayıt: show_vat kapalı ama prices_include_vat açık kalmış.
    final legacy = Quote(
      id: 10,
      customerId: 1,
      title: 'Eski',
      subtotalUsd: 25,
      subtotal: 1000,
      vatTotalUsd: 5,
      vatTotal: 200,
      totalAmountUsd: 30,
      totalAmount: 1200,
      status: 'draft',
      pricesIncludeVat: true,
      showVat: false,
      createdAt: DateTime(2026),
      items: const [],
    );
    expect(legacy.customerTotal, 1000);
    expect(
      QuoteDocumentService.conditionTexts(legacy),
      contains('Fiyatlar KDV hariçtir.'),
    );
  });

  test('PDF her iki modda ve üç stilde üretilir', () async {
    for (final vatOn in [true, false]) {
      for (final style in QuotePdfStyle.values) {
        final bytes = await QuoteDocumentService.buildQuotePdf(
          quote: vatQuote(vatOn: vatOn, secondLine: true),
          customer: null,
          user: null,
          style: style,
        );
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      }
    }
  });
}
