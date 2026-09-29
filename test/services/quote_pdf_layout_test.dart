import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:teklif_pro/services/pdf/quote_document_kind.dart';
import 'package:teklif_pro/services/pdf/quote_pdf_style.dart';
import 'package:teklif_pro/services/quote_document_service.dart';

import 'quote_pdf_fixtures.dart';

/// Üretilen PDF'teki sayfa sayısı (`/Type /Page`, `/Pages` hariç).
int pageCount(List<int> bytes) =>
    RegExp(r'/Type\s*/Page(?![s\w])').allMatches(latin1.decode(bytes)).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
    // Font önbelleğini test zone'undan bağımsız ısıt.
    await QuoteDocumentService.buildQuotePdf(
      quote: pdfFixtureQuote(items: 1),
      customer: null,
      user: null,
    );
  });

  Future<int> pagesOf(
    String scenario,
    QuotePdfStyle style, {
    bool? showVat,
  }) async {
    final bytes = await QuoteDocumentService.buildQuotePdf(
      quote: pdfScenarios()[scenario]!,
      customer: pdfFixtureCustomer,
      user: pdfFixtureUser,
      style: style,
      showVat: showVat,
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    return pageCount(bytes);
  }

  group('TP-017 kompakt PDF: sayfa bütçesi', () {
    // Önceki (TP-015C) düzen: kısa_3 = 2 sayfa (Sade/Kurumsal), orta_15 = 2,
    // uzun_45 = 4. Bu tavanlar kompaktlığın gerilememesini korur.
    const ceilings = <String, int>{
      'kisa_3': 1,
      'orta_15': 1,
      'karma_kur_12': 1,
      'kdvsiz_15': 1,
      'uzun_sartlar_8': 1,
      'uzun_45': 3,
    };
    for (final style in QuotePdfStyle.values) {
      for (final entry in ceilings.entries) {
        test(
          '${entry.key} ${style.name} en çok ${entry.value} sayfa',
          () async {
            expect(
              await pagesOf(entry.key, style),
              lessThanOrEqualTo(entry.value),
            );
          },
        );
      }
    }

    test(
      'imza bloğu tek başına sayfa üretmez: kısa teklif tek sayfa',
      () async {
        for (final style in QuotePdfStyle.values) {
          expect(await pagesOf('kisa_3', style), 1, reason: style.name);
        }
      },
    );

    test('proforma türü de tek sayfaya sığar', () async {
      final bytes = await QuoteDocumentService.buildQuotePdf(
        quote: pdfScenarios()['orta_15']!,
        customer: pdfFixtureCustomer,
        user: pdfFixtureUser,
        kind: QuoteDocumentKind.proforma,
      );
      expect(pageCount(bytes), 1);
    });
  });

  group('TP-017 müşteri bloğu: snapshot-first', () {
    test('kaydedilmiş revizyon canlı müşteri kartından etkilenmez', () {
      final r0 = pdfFixtureQuote(items: 2, company: 'Eski Snapshot A.Ş.');
      final fields = QuoteDocumentService.customerFields(
        r0,
        pdfFixtureCustomer, // canlı kart sonradan değişmiş
      );
      final map = {for (final f in fields) f.label: f.value};

      expect(map['Firma Adı'], 'Eski Snapshot A.Ş.');
      expect(map['Yetkili'], 'Ahmet Yılmaz');
      expect(map['Telefon'], '0555 111 22 33');
      expect(map['E-posta'], 'ahmet@ornek-lojistik.com');
      expect(map['Vergi Bilgisi'], 'VD: Başakşehir - VN: 1234567890');
      expect(map['Adres'], contains('Organize Sanayi'));
      for (final value in map.values) {
        expect(value, isNot(contains('Canlı')));
        expect(value, isNot(contains('canli@')));
      }
    });

    test(
      'yeni revizyon da kendi snapshot\'ını kullanır, canlı kart öne geçmez',
      () {
        final r1 = pdfFixtureQuote(items: 2, company: 'Yeni Snapshot Ltd.');
        final fields = QuoteDocumentService.customerFields(
          r1,
          pdfFixtureCustomer,
        );
        expect(fields.first.value, 'Yeni Snapshot Ltd.');
      },
    );

    test('snapshot boş/null legacy teklifte canlı müşteri yedeği çalışır', () {
      final legacy = pdfFixtureQuote(items: 2, legacyBlankSnapshot: true);
      final map = {
        for (final f in QuoteDocumentService.customerFields(
          legacy,
          pdfFixtureCustomer,
        ))
          f.label: f.value,
      };
      expect(map['Firma Adı'], 'Canlı Kart Adı A.Ş.');
      expect(map['Yetkili'], 'Canlı Yetkili');
      expect(map['Telefon'], '0000 000 00 00');
      expect(map['E-posta'], 'canli@example.com');
      expect(map['Vergi Bilgisi'], 'VD: Canlı VD - VN: 0000000000');
      expect(map['Adres'], 'Canlı Adres');
    });

    test(
      'snapshot ve canlı kart yoksa alanlar "-" olur; E-posta/Vergi atlanır',
      () {
        final legacy = pdfFixtureQuote(items: 1, legacyBlankSnapshot: true);
        final fields = QuoteDocumentService.customerFields(legacy, null);
        final map = {for (final f in fields) f.label: f.value};
        expect(map['Firma Adı'], '-');
        expect(map['Adres'], '-');
        expect(map.containsKey('E-posta'), isFalse);
        expect(map.containsKey('Vergi Bilgisi'), isFalse);
      },
    );

    test('showTaxDetails=false vergi satırını gizler', () {
      final fields = QuoteDocumentService.customerFields(
        pdfFixtureQuote(items: 1),
        null,
        showTaxDetails: false,
      );
      expect(fields.any((f) => f.label == 'Vergi Bilgisi'), isFalse);
    });
  });

  group('TP-017 kalem ve toplam sözleşmeleri', () {
    test(
      'kalem başlıkları: KDV yalnız showVat iken; Kod/Birim ayrı kolon değil',
      () {
        expect(QuoteDocumentService.itemTableHeaders(), [
          'No',
          'Ürün / Hizmet',
          'Miktar',
          'Birim Fiyat',
          'Birim TL',
          'KDV',
          'Toplam TL',
        ]);
        expect(QuoteDocumentService.itemTableHeaders(showVat: false), [
          'No',
          'Ürün / Hizmet',
          'Miktar',
          'Birim Fiyat',
          'Birim TL',
          'Toplam TL',
        ]);
      },
    );

    test('toplam satırları eskisiyle aynı etiket ve sırada', () {
      final usd = pdfFixtureQuote(items: 3);
      expect(QuoteDocumentService.summaryRowLabels(usd, showVat: true), [
        'Ara Toplam (USD karşılığı)',
        'Ara Toplam (TL)',
        'KDV (USD karşılığı)',
        'Toplam KDV (TL)',
        'Genel Toplam (USD karşılığı)',
        'Genel Toplam (TL)',
      ]);
      expect(QuoteDocumentService.summaryRowLabels(usd, showVat: false), [
        'Genel Toplam (USD karşılığı)',
        'Genel Toplam (TL)',
      ]);
      final mixed = pdfFixtureQuote(items: 6, eur: true);
      final labels = QuoteDocumentService.summaryRowLabels(
        mixed,
        showVat: true,
      );
      expect(labels.take(2), [
        'USD kalemleri (KDV hariç)',
        'EUR kalemleri (KDV hariç)',
      ]);
      expect(labels.last, 'Genel Toplam (TL)');
    });

    test('teklif PDF\'inde yeni bir yuvarlama satırı veya iş kuralı yok', () {
      final labels = QuoteDocumentService.summaryRowLabels(
        pdfFixtureQuote(items: 4),
        showVat: true,
      );
      expect(labels.any((l) => l.toLowerCase().contains('yuvarlama')), isFalse);
    });

    test(
      'ürün hücresi: dahili SKU gizlenir, koda eşit ilk satır tekrarlanmaz',
      () {
        final internal = QuoteDocumentService.productCellParts(
          'v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8',
          '2MP Fixed Bullet Network Kamera\nIP67, 30 m IR',
        );
        expect(internal.code, 'DS-2CD1023G2-LIUF');
        expect(internal.lines, [
          '2MP Fixed Bullet Network Kamera',
          'IP67, 30 m IR',
        ]);
        expect(internal.code.contains('|'), isFalse);

        final dup = QuoteDocumentService.productCellParts(
          'DS-7608NI-Q2/8P',
          'DS-7608NI-Q2/8P\n8 Kanal NVR',
        );
        expect(dup.lines, ['8 Kanal NVR']);

        final none = QuoteDocumentService.productCellParts(
          null,
          'Montaj hizmeti',
        );
        expect(none.code, '-');
        expect(none.lines, ['Montaj hizmeti']);
      },
    );

    test(
      'koşul cümleleri gruplanır; uzun cümle tek başına kalır, içerik kaybolmaz',
      () {
        final lines = QuoteDocumentService.conditionTexts(
          pdfFixtureQuote(items: 2),
          showVat: true,
        );
        final groups = QuoteDocumentService.packConditionLines(lines);
        expect(groups.length, lessThan(lines.length));
        expect(
          groups.expand((g) => g).toList(),
          lines.map((l) => l.trim()).toList(),
        );
        for (final group in groups) {
          if (group.length > 1) {
            expect(group.every((t) => t.length <= 52), isTrue);
          }
        }
      },
    );
  });

  group('TP-017 stil kimliği korunur', () {
    test('üç stil ayrı ve tutarlı; kompaktlık dikey boşluğu azaltır', () {
      expect(QuotePdfStyle.values, hasLength(3));
      expect(QuotePdfStyle.sade.config.showCompanyBox, isFalse);
      expect(QuotePdfStyle.kurumsal.config.showCompanyBox, isTrue);
      expect(QuotePdfStyle.teknik.config.compactRows, isTrue);
      final pads = QuotePdfStyle.values
          .map((s) => s.config.rowVerticalPadding)
          .toList();
      expect(pads.every((p) => p > 0 && p < 4), isTrue);
      // Yazı tipleri küçültülerek yer kazanılmadı: gövde fontu >= 7.8 (önceki alt sınır).
      for (final style in QuotePdfStyle.values) {
        expect(style.config.bodyFontSize, greaterThanOrEqualTo(7.8));
      }
    });

    test('TP-019H: üç stil ilk bakışta ayrışır', () {
      final sade = QuotePdfStyle.sade.config;
      final kurumsal = QuotePdfStyle.kurumsal.config;
      final teknik = QuotePdfStyle.teknik.config;
      // Sade: dolgu yok, zebra yok, en küçük logo.
      expect(sade.minimal, isTrue);
      expect(sade.alternateRowColor, isNull);
      expect(sade.tableHeaderBg, PdfColors.white);
      // Kurumsal: renkli başlık bandı ve iletişim alt bilgisi.
      expect(kurumsal.headerBand, isTrue);
      expect(kurumsal.showContactFooter, isTrue);
      // Teknik: model kodu ayrı satırda.
      expect(teknik.codeOnOwnLine, isTrue);
      for (final c in [sade, kurumsal, teknik]) {
        final flags = [c.minimal, c.headerBand, c.codeOnOwnLine];
        expect(flags.where((f) => f), hasLength(1), reason: c.name);
      }
      expect(sade.logoHeight, lessThan(teknik.logoHeight));
      expect(teknik.logoHeight, lessThan(kurumsal.logoHeight));
    });
  });
}
