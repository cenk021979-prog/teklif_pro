import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:teklif_pro/core/quote_calculation.dart';
import 'package:teklif_pro/models/project.dart';
import 'package:teklif_pro/models/project_document.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/services/pdf/quote_document_kind.dart';
import 'package:teklif_pro/services/pdf/quote_pdf_style.dart';
import 'package:teklif_pro/services/quote_document_service.dart';

Quote documentQuote(int id, {int rows = 1}) {
  final money = QuoteCalculation.calculate(
    [
      for (var i = 0; i < rows; i++)
        QuoteItem(
          productCode: 'ÜRÜN-$i',
          description:
              'Güvenlik cihazı ${i + 1} - iç ve dış ortam montaj hizmeti',
          priceCurrency: id == 1 ? 'USD' : 'EUR',
          sourceListPrice: 100,
          quantity: 2,
          unit: 'Adet',
          discountRate: 10,
          unitPriceUsd: 0,
          unitPrice: 0,
          vatRate: 20,
          totalPriceUsd: 0,
          totalPrice: 0,
        ),
    ],
    usdTry: id == 1 ? 40 : 42,
    eurTry: 50,
  );
  return Quote(
    id: id,
    customerId: 1,
    quoteCode: 'DOC-$id-R0',
    title: 'Kayıtlı teklif $id',
    customerCompanyName: 'Örnek Müşteri A.Ş.',
    customerContactName: 'Çağrı Öztürk',
    customerAddress: 'İstanbul / Türkiye',
    customerTaxOffice: 'Üsküdar',
    customerTaxNumber: '1234567890',
    subtotalUsd: money.subtotalUsd,
    subtotal: money.subtotalTry,
    vatTotalUsd: money.vatUsd,
    vatTotal: money.vatTry,
    totalAmountUsd: money.totalUsd,
    totalAmount: money.totalTry,
    exchangeRate: id == 1 ? 40 : 42,
    exchangeRateDate: DateTime(2026, 9, id == 1 ? 18 : 21),
    exchangeRateSource: 'Kayıtlı USD kuru',
    eurExchangeRate: id == 1 ? null : 50,
    eurExchangeRateDate: id == 1 ? null : DateTime(2026, 9, 21),
    eurExchangeRateSource: 'Kayıtlı EUR kuru',
    status: 'sent',
    pricesIncludeVat: true,
    createdAt: DateTime(2026, 9, 21),
    deliveryTime: '7 iş günü',
    paymentTerms: '%50 peşin, kalan teslimde',
    items: money.items,
  );
}

ProjectDocument documentFixture({int count = 2, int rows = 1}) {
  final sections = [
    for (var i = 1; i <= count; i++)
      ProjectDocumentSection(
        title: i == 1
            ? 'Kamera ve güvenlik sistemi'
            : 'İnterkom ve geçiş kontrolü',
        quote: documentQuote(i, rows: rows),
      ),
  ];
  return ProjectDocument(
    project: Project(
      id: 7,
      customerId: 1,
      customerCompanyName: 'Güncel isim kullanılmamalı',
      title: 'Örnek Konut Projesi',
      description: 'Ortak alanlar için güvenlik ve iletişim sistemi',
      status: 'in_progress',
      isActive: true,
      sections: const [],
      totalAmountUsd: sections.fold(0, (v, s) => v + s.quote.totalAmountUsd),
      totalAmount: sections.fold(0, (v, s) => v + s.quote.totalAmount),
      includedQuoteCount: count,
      excludedQuoteCount: 1,
      missingExchangeRateCount: 0,
      totalsNote:
          'Tüm aktif alt teklifler dahildir; pasif teklifler hariçtir. TL karşılıkları kayıtlı kurlardan oluşur.',
    ),
    sections: sections,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test(
    'project native totals preserve currencies and different quote rates',
    () {
      final document = documentFixture();
      expect(document.nativeTotals, {'USD': 216, 'EUR': 216});
      expect(document.project.totalAmount, 19440);
      expect(document.sections[1].quote.exchangeRate, 42);
    },
  );
  test('empty project cannot become a misleading zero document', () async {
    await expectLater(
      QuoteDocumentService.buildProjectPdf(
        snapshot: documentFixture(count: 0),
        user: null,
      ),
      throwsArgumentError,
    );
  });
  test('one-section project and standalone proforma are supported', () async {
    expect(
      await QuoteDocumentService.buildProjectPdf(
        snapshot: documentFixture(count: 1),
        user: null,
      ),
      isNotEmpty,
    );
    expect(
      await QuoteDocumentService.buildQuotePdf(
        quote: documentQuote(2),
        customer: null,
        user: null,
        kind: QuoteDocumentKind.proforma,
      ),
      isNotEmpty,
    );
  });
  for (final style in QuotePdfStyle.values) {
    for (final kind in QuoteDocumentKind.values) {
      test('multi-page project ${style.name} ${kind.name}', () async {
        final bytes = await QuoteDocumentService.buildProjectPdf(
          snapshot: documentFixture(rows: 35),
          user: null,
          style: style,
          kind: kind,
        );
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
        if (const bool.fromEnvironment('WRITE_PDF_SAMPLES')) {
          final dir = Directory('build/pdf_qa')..createSync(recursive: true);
          File(
            '${dir.path}/project_${style.name}_${kind.name}.pdf',
          ).writeAsBytesSync(bytes);
        }
      });
    }
  }
}
