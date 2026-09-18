import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/models/user.dart';
import 'package:teklif_pro/services/pdf/quote_pdf_style.dart';
import 'package:teklif_pro/services/quote_document_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  Quote createTestQuote({
    String? taxOffice,
    String? taxNumber,
    String? email,
  }) {
    return Quote(
      id: 1,
      customerId: 1,
      quoteCode: 'TEST-001',
      title: 'Smoke Test Quote',
      customerCompanyName: 'Acme Ltd',
      customerContactName: 'Jane Doe',
      customerPhone: '+90 555 000 00 00',
      customerAddress: 'Istanbul',
      customerEmail: email,
      customerTaxOffice: taxOffice,
      customerTaxNumber: taxNumber,
      subtotalUsd: 100,
      subtotal: 3800,
      vatTotalUsd: 20,
      vatTotal: 760,
      totalAmountUsd: 120,
      totalAmount: 4560,
      exchangeRate: 38,
      exchangeRateDate: DateTime(2026, 3, 24),
      exchangeRateSource: 'TCMB',
      status: 'draft',
      issuedAt: DateTime(2026, 3, 24),
      validUntil: DateTime(2026, 4, 24),
      deliveryTime: '7 days',
      paymentTerms: 'Cash',
      termsAndConditions: 'Standard terms apply.',
      pricesIncludeVat: false,
      notes: 'Generated in test.',
      createdAt: DateTime(2026, 3, 24),
      items: const [
        QuoteItem(
          productCode: 'PRD-001',
          description: 'Test Product',
          quantity: 1,
          unit: 'Adet',
          unitPriceUsd: 100,
          unitPrice: 3800,
          vatRate: 20,
          totalPriceUsd: 120,
          totalPrice: 4560,
        ),
      ],
    );
  }

  final testCustomer = Customer(
    id: 1,
    fullName: 'Acme Ltd',
    contactName: 'Jane Doe',
    email: 'jane@example.com',
    phone: '+90 555 000 00 00',
    address: 'Istanbul',
    taxOffice: 'Kadikoy',
    taxNumber: '1234567890',
  );

  final testUser = User(
    id: 1,
    email: 'info@example.com',
    fullName: 'John Doe',
    phone: '+90 555 111 11 11',
    companyName: 'Gude Teknoloji',
  );

  group('QuotePdfStyle Enum and Config Tests', () {
    test('fromString parses correctly and falls back to kurumsal', () {
      expect(QuotePdfStyle.fromString('sade'), QuotePdfStyle.sade);
      expect(QuotePdfStyle.fromString('SADE'), QuotePdfStyle.sade);
      expect(QuotePdfStyle.fromString('kurumsal'), QuotePdfStyle.kurumsal);
      expect(QuotePdfStyle.fromString('teknik'), QuotePdfStyle.teknik);
      expect(QuotePdfStyle.fromString('TEKNIK'), QuotePdfStyle.teknik);
      expect(QuotePdfStyle.fromString(null), QuotePdfStyle.kurumsal);
      expect(QuotePdfStyle.fromString('bilinmeyen'), QuotePdfStyle.kurumsal);
      expect(QuotePdfStyle.fromString(''), QuotePdfStyle.kurumsal);
    });

    test('Each style returns appropriate theme configuration', () {
      for (final style in QuotePdfStyle.values) {
        final config = style.config;
        expect(config.name, isNotEmpty);
        expect(config.pageMargin, greaterThan(0));
        expect(config.bodyFontSize, greaterThan(0));
        expect(config.cellPadding, greaterThan(0));
      }

      expect(QuotePdfStyle.sade.config.showCompanyBox, isFalse);
      expect(QuotePdfStyle.kurumsal.config.showCompanyBox, isTrue);
      expect(QuotePdfStyle.teknik.config.compactRows, isTrue);
    });
  });

  group('QuoteDocumentService Build Tests', () {
    test('buildQuotePdf with default style returns valid pdf', () async {
      final quote = createTestQuote();
      final bytes = await QuoteDocumentService.buildQuotePdf(
        quote: quote,
        customer: testCustomer,
        user: testUser,
      );

      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    test('buildQuotePdf renders successfully for all 3 styles', () async {
      final quote = createTestQuote(
        taxOffice: 'Mecidiyekoy',
        taxNumber: '9876543210',
        email: 'acme@example.com',
      );

      for (final style in QuotePdfStyle.values) {
        final bytes = await QuoteDocumentService.buildQuotePdf(
          quote: quote,
          customer: testCustomer,
          user: testUser,
          style: style,
        );

        expect(bytes, isNotEmpty, reason: 'Style ${style.name} should generate valid bytes');
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      }
    });

    test('buildQuotePdf handles empty customer and tax details safely', () async {
      final quote = createTestQuote(taxOffice: null, taxNumber: null, email: null);
      final bytes = await QuoteDocumentService.buildQuotePdf(
        quote: quote,
        customer: null,
        user: null,
        style: QuotePdfStyle.kurumsal,
      );

      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  });
}
