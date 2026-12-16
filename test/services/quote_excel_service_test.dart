// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/models/user.dart';
import 'package:teklif_pro/services/quote_excel_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  Quote createMultiCurrencyQuote({bool legacySnapshot = false}) {
    return Quote(
      id: 101,
      customerId: 12,
      quoteCode: 'TK260921-01',
      title: 'Kamera ve Yangın Sistemi Teklifi',
      customerCompanyName: legacySnapshot ? null : 'Hedef Bilişim A.Ş.',
      customerContactName: legacySnapshot ? '' : 'Ahmet Yılmaz',
      customerPhone: legacySnapshot ? '   ' : '0555 111 22 33',
      customerEmail: legacySnapshot ? null : 'ahmet@hedef.com',
      customerAddress: legacySnapshot ? null : 'Kadıköy, İstanbul',
      subtotalUsd: 1500,
      subtotal: 57000,
      vatTotalUsd: 300,
      vatTotal: 11400,
      totalAmountUsd: 1800,
      totalAmount: 68400,
      exchangeRate: 38.0,
      exchangeRateDate: DateTime(2026, 9, 21),
      exchangeRateSource: 'TCMB',
      eurExchangeRate: 41.5,
      eurExchangeRateDate: DateTime(2026, 9, 21),
      eurExchangeRateSource: 'TCMB',
      status: 'draft',
      issuedAt: DateTime(2026, 9, 21),
      validUntil: DateTime(2026, 10, 21),
      deliveryTime: '3 iş günü',
      paymentTerms: '30 gün vadeli',
      termsAndConditions: 'Montaj ve devreye alma dahildir.',
      pricesIncludeVat: false,
      notes: 'Kablo mesafesi azami 80 metredir.',
      createdAt: DateTime(2026, 9, 21),
      items: const [
        QuoteItem(
          productCode: 'IPC-200',
          description: '2 MP IP Bullet Kamera',
          quantity: 4,
          unit: 'Adet',
          priceCurrency: 'USD',
          sourceListPrice: 120,
          sourceUnitPrice: 100,
          sourceTotalPrice: 400,
          unitPriceUsd: 100,
          discountRate: 16.67,
          unitPrice: 3800,
          vatRate: 20,
          totalPriceUsd: 480,
          totalPrice: 18240,
        ),
        QuoteItem(
          productCode: 'NVR-4K',
          description: '8 Kanal NVR Kayıt Cihazı',
          quantity: 1,
          unit: 'Adet',
          priceCurrency: 'EUR',
          sourceListPrice: 250,
          sourceUnitPrice: 200,
          sourceTotalPrice: 200,
          unitPriceUsd: 218.42,
          discountRate: 20.0,
          unitPrice: 8300,
          vatRate: 20,
          totalPriceUsd: 262.1,
          totalPrice: 9960,
        ),
        QuoteItem(
          productCode: 'SRF-01',
          description: 'Montaj ve Kablolama Hizmeti',
          quantity: 1,
          unit: 'Hizmet',
          priceCurrency: 'TRY',
          sourceListPrice: 5000,
          sourceUnitPrice: 4500,
          sourceTotalPrice: 4500,
          unitPriceUsd: 118.42,
          discountRate: 10.0,
          unitPrice: 4500,
          vatRate: 20,
          totalPriceUsd: 142.1,
          totalPrice: 5400,
        ),
      ],
    );
  }

  const testCustomer = Customer(
    id: 12,
    fullName: 'Hedef Bilişim A.Ş.',
    contactName: 'Ahmet Yılmaz',
    phone: '0555 111 22 33',
    email: 'ahmet@hedef.com',
    address: 'Kadıköy, İstanbul',
    taxOffice: 'Kadıköy',
    taxNumber: '1234567890',
  );

  final testUser = User(
    id: 1,
    email: 'cenk@teklifpro.com',
    fullName: 'Cenk Yöneticisi',
    companyName: 'Güde Teknoloji Ltd.',
    phone: '0216 000 00 00',
  );

  test('safeFileName returns sanitized and formatted filename', () {
    final quote = createMultiCurrencyQuote();
    final name = QuoteExcelService.safeFileName(quote, testCustomer);
    expect(name, contains('TK260921-01'));
    expect(name, contains('Hedef_Biliim_A'));
    expect(name.endsWith('.xlsx'), isTrue);
  });

  test('buildQuoteXlsx generates valid OpenXML ZIP archive with all required parts', () {
    final quote = createMultiCurrencyQuote();
    final bytes = QuoteExcelService.buildQuoteXlsx(
      quote: quote,
      customer: testCustomer,
      user: testUser,
    );

    expect(bytes, isNotEmpty);

    // Decode zip archive
    final archive = ZipDecoder().decodeBytes(bytes);
    final fileNames = archive.files.map((f) => f.name).toSet();

    expect(fileNames.contains('[Content_Types].xml'), isTrue);
    expect(fileNames.contains('_rels/.rels'), isTrue);
    expect(fileNames.contains('xl/workbook.xml'), isTrue);
    expect(fileNames.contains('xl/_rels/workbook.xml.rels'), isTrue);
    expect(fileNames.contains('xl/styles.xml'), isTrue);
    expect(fileNames.contains('xl/worksheets/sheet1.xml'), isTrue);
  });

  test('sheet1.xml contains company, customer, multi-currency items, and conditions', () {
    final quote = createMultiCurrencyQuote();
    final bytes = QuoteExcelService.buildQuoteXlsx(
      quote: quote,
      customer: testCustomer,
      user: testUser,
    );

    final archive = ZipDecoder().decodeBytes(bytes);
    final sheetFile = archive.findFile('xl/worksheets/sheet1.xml')!;
    final sheetContent = utf8.decode(sheetFile.content as List<int>);

    // Verify company & customer details
    expect(sheetContent, contains('Güde Teknoloji Ltd.'));
    expect(sheetContent, contains('Hedef Bilişim A.Ş.'));
    expect(sheetContent, contains('TK260921-01'));
    expect(sheetContent, contains('Ahmet Yılmaz'));

    // Verify items
    expect(sheetContent, contains('IPC-200'));
    expect(sheetContent, contains('NVR-4K'));
    expect(sheetContent, contains('SRF-01'));

    // Verify multiple currencies
    expect(sheetContent, contains('USD'));
    expect(sheetContent, contains('EUR'));
    expect(sheetContent, contains('TRY'));

    // Verify conditions & terms
    expect(sheetContent, contains('Montaj ve devreye alma dahildir.'));
    expect(sheetContent, contains('30 gün vadeli'));
  });

  // TP-015C.1: R0 kaydedildikten sonra Customer kartı değişmiş senaryosu.
  const editedCustomer = Customer(
    id: 12,
    fullName: 'Yeni Unvan Teknoloji Ltd.',
    contactName: 'Zeynep Kaya',
    phone: '0532 999 88 77',
    email: 'yeni@unvan.com',
    address: 'Ankara, Çankaya',
  );

  String sheetXmlOf(Quote quote, Customer? customer) {
    final bytes = QuoteExcelService.buildQuoteXlsx(
      quote: quote,
      customer: customer,
      user: testUser,
    );
    final archive = ZipDecoder().decodeBytes(bytes);
    return utf8.decode(
      archive.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
    );
  }

  test('Müşteri Excel dosyasında yalnız net satış fiyatı bulunur', () {
    final xml = sheetXmlOf(createMultiCurrencyQuote(), null);
    expect(xml, isNot(contains('Liste Fiyatı')));
    expect(xml, isNot(contains('İskonto')));
    expect(xml, isNot(contains('<v>16.67</v>')));
    expect(xml, isNot(contains('<v>120.0</v>')));
    expect(xml, contains('r="F8" s="6" t="n"><v>100'));
    expect(xml, contains('r="H8" s="6" t="n"><v>400'));
  });

  test('kaydedilmiş revizyon Excel çıktısı canlı müşteri kartı değişse de snapshot değerlerini kullanır', () {
    final xml = sheetXmlOf(createMultiCurrencyQuote(), editedCustomer);

    expect(xml, contains('Hedef Bilişim A.Ş.'));
    expect(xml, contains('Ahmet Yılmaz'));
    expect(xml, contains('0555 111 22 33'));
    expect(xml, contains('ahmet@hedef.com'));
    expect(xml, contains('Kadıköy, İstanbul'));

    expect(xml, isNot(contains('Yeni Unvan')));
    expect(xml, isNot(contains('Zeynep Kaya')));
    expect(xml, isNot(contains('0532 999 88 77')));
    expect(xml, isNot(contains('yeni@unvan.com')));
    expect(xml, isNot(contains('Çankaya')));
  });

  test('safeFileName canlı müşteri unvanı değişse de snapshot unvanını kullanır', () {
    final name = QuoteExcelService.safeFileName(
      createMultiCurrencyQuote(),
      editedCustomer,
    );

    expect(name, contains('Hedef_Biliim_A'));
    expect(name, isNot(contains('Yeni_Unvan')));
  });

  test('snapshot alanları boş/null legacy teklifte canlı müşteri fallback çalışır', () {
    final legacy = createMultiCurrencyQuote(legacySnapshot: true);
    final xml = sheetXmlOf(legacy, editedCustomer);

    expect(xml, contains('Yeni Unvan Teknoloji Ltd.'));
    expect(xml, contains('Zeynep Kaya'));
    expect(xml, contains('0532 999 88 77'));
    expect(xml, contains('yeni@unvan.com'));
    expect(xml, contains('Ankara, Çankaya'));
    expect(xml, isNot(contains('Hedef Bilişim')));

    expect(
      QuoteExcelService.safeFileName(legacy, editedCustomer),
      contains('Yeni_Unvan'),
    );
  });

  test('snapshot boş ve canlı müşteri yoksa alanlar "-" ile gösterilir', () {
    final xml = sheetXmlOf(createMultiCurrencyQuote(legacySnapshot: true), null);

    expect(xml, isNot(contains('Hedef Bilişim')));
    expect(xml, contains('>-<'));
  });
}

