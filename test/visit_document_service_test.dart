import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/user.dart';
import 'package:teklif_pro/models/visit.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/visit_provider.dart';
import 'package:teklif_pro/screens/visits/visit_detail_screen.dart';
import 'package:teklif_pro/screens/visits/visit_form_screen.dart';
import 'package:teklif_pro/services/visit_document_service.dart';

class _TestVisitProvider extends VisitProvider {
  final List<ServiceVisit> _seeded;

  _TestVisitProvider(this._seeded);

  @override
  List<ServiceVisit> get items => _seeded;

  @override
  bool get loading => false;

  @override
  Future<void> load() async {}
}

class _TestCustomerProvider extends CustomerProvider {
  final List<Customer> _seeded;

  _TestCustomerProvider(this._seeded);

  @override
  List<Customer> get items => _seeded;

  @override
  bool get loading => false;

  @override
  Future<void> load() async {}
}

class _TestProductProvider extends ProductProvider {
  final List<Product> _seeded;

  _TestProductProvider(this._seeded);

  @override
  List<Product> get items => _seeded;

  @override
  bool get loading => false;

  @override
  Future<void> load() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  group('TP-015B.2 — 1. Rounding Tests (roundToNearest50TL & formatCustomerTl)', () {
    test('roundToNearest50TL follows half-up 50 TL rounding rules', () {
      expect(roundToNearest50TL(873), 850);
      expect(roundToNearest50TL(880), 900);
      expect(roundToNearest50TL(875), 900);
      expect(roundToNearest50TL(1024), 1000);
      expect(roundToNearest50TL(1026), 1050);
      expect(roundToNearest50TL(0), 0);
    });

    test('formatCustomerTl formats whole TL without kuruş', () {
      expect(formatCustomerTl(850), '850 TL');
      expect(formatCustomerTl(1250), '1.250 TL');
      expect(formatCustomerTl(12450), '12.450 TL');
      expect(formatCustomerTl(850).contains(',00'), isFalse);
    });
  });

  group('TP-015B.2 — 2. Customer Presentation Tests (PDF & Customer Summary)', () {
    test('VisitDocumentService and customerPricing contain only whole TL, no USD/rate/kuruş, and keep item-total math consistent', () async {
      final visit = ServiceVisit(
        id: 1,
        customerId: 1,
        serviceCode: 'SRVTEST000001',
        scheduledDate: DateTime(2026, 3, 24, 10, 30),
        actualDate: DateTime(2026, 3, 24, 11, 15),
        status: 'completed',
        customerCompanyName: 'Acme Ltd',
        customerContactName: 'Jane Doe',
        customerPhone: '+90 555 000 00 00',
        customerAddress: 'Istanbul',
        complaint: 'Kombi periyodik bakimi',
        technicianName: 'Teknisyen 1',
        laborAmountUsd: 30,
        laborAmount: 1140,
        vatRate: 20,
        materialTotalUsd: 100,
        materialTotal: 3800,
        vatTotalUsd: 26,
        vatTotal: 988,
        grandTotalUsd: 156,
        grandTotal: 5928,
        exchangeRate: 38,
        exchangeRateDate: DateTime(2026, 3, 24),
        exchangeRateSource: 'TCMB',
        notes: 'Yerinde test tamamlandi.',
        technicianNotes: 'Filtre temizlendi.',
        createdAt: DateTime(2026, 3, 24),
        items: const [
          ServiceVisitItem(
            productCode: 'PRD-001',
            materialName: 'Filtre temizleme',
            quantity: 1,
            unitPriceUsd: 50,
            unitPrice: 1900,
            totalPriceUsd: 50,
            totalPrice: 1900,
          ),
          ServiceVisitItem(
            productCode: 'PRD-002',
            materialName: 'Gaz kontrolu',
            quantity: 1,
            unitPriceUsd: 50,
            unitPrice: 1900,
            totalPriceUsd: 50,
            totalPrice: 1900,
          ),
        ],
      );

      final pricing = visit.customerPricing;
      expect(pricing.grandTotalTl, 5950);
      expect(pricing.formattedGrandTotalTl, '5.950 TL');
      expect(
        pricing.items.fold<int>(0, (sum, item) => sum + item.totalPriceTl),
        pricing.materialTotalTl,
      );
      expect(
        pricing.materialTotalTl + pricing.laborAmountTl + pricing.vatTotalTl,
        pricing.grandTotalTl,
      );

      final customer = Customer(
        id: 1,
        fullName: 'Acme Ltd',
        contactName: 'Jane Doe',
        email: 'jane@example.com',
        phone: '+90 555 000 00 00',
        address: 'Istanbul',
      );
      final user = User(
        id: 1,
        email: 'info@example.com',
        fullName: 'John Doe',
        phone: '+90 555 111 11 11',
        companyName: 'Gude Teknoloji',
      );

      final customerTexts = VisitDocumentService.collectDocumentVisibleStrings(
        visit: visit,
        customer: customer,
        user: user,
      ).join(' | ');

      expect(customerTexts.contains('USD'), isFalse);
      expect(customerTexts.contains(r'$'), isFalse);
      expect(customerTexts.contains('USD/TRY'), isFalse);
      expect(customerTexts.contains('TCMB'), isFalse);
      expect(customerTexts.contains('Kur Tarihi'), isFalse);
      expect(customerTexts.contains(',00'), isFalse);
      expect(customerTexts.contains('5.950 TL'), isTrue);
      expect(customerTexts.contains('1.900 TL'), isTrue);
      expect(customerTexts.contains('3.800 TL'), isTrue);

      final bytes = await VisitDocumentService.buildVisitPdf(
        visit: visit,
        customer: customer,
        user: user,
      );

      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    testWidgets('VisitDetailScreen shows only rounded whole-TL values and hides USD/exchange rate from customer view', (tester) async {
      final visit = ServiceVisit(
        id: 10,
        customerId: 1,
        serviceCode: 'SRV260929-000010',
        scheduledDate: DateTime(2026, 9, 29, 14, 0),
        status: 'completed',
        customerCompanyName: 'Müşteri A.Ş.',
        laborAmountUsd: 0,
        laborAmount: 0,
        vatRate: 0,
        materialTotalUsd: 17.50,
        materialTotal: 856.63,
        vatTotalUsd: 0,
        vatTotal: 0,
        grandTotalUsd: 17.50,
        grandTotal: 856.63,
        exchangeRate: 48.95,
        exchangeRateDate: DateTime(2026, 9, 29),
        exchangeRateSource: 'TCMB',
        createdAt: DateTime(2026, 9, 29),
        items: const [
          ServiceVisitItem(
            productCode: 'SRV-01',
            materialName: 'Kamera Bakım Servisi',
            quantity: 1,
            unitPriceUsd: 17.50,
            unitPrice: 856.63,
            totalPriceUsd: 17.50,
            totalPrice: 856.63,
          ),
        ],
      );

      final customer = Customer(
        id: 1,
        fullName: 'Müşteri A.Ş.',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<VisitProvider>.value(
              value: _TestVisitProvider([visit]),
            ),
            ChangeNotifierProvider<CustomerProvider>.value(
              value: _TestCustomerProvider([customer]),
            ),
          ],
          child: const MaterialApp(
            home: VisitDetailScreen(visitId: 10),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final renderedTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
      final joined = renderedTexts.join(' | ');

      expect(joined.contains('850 TL'), isTrue);
      expect(joined.contains('USD'), isFalse);
      expect(joined.contains(r'$'), isFalse);
      expect(joined.contains('USD/TRY'), isFalse);
      expect(joined.contains('TCMB'), isFalse);
      expect(joined.contains('Kur Tarihi'), isFalse);
      expect(joined.contains(',00'), isFalse);
    });
  });

  group('TP-015B.2 — 3. Internal Presentation & 4. Exchange Rate Snapshot Persistence', () {
    test('ServiceVisit preserves internal USD, exchangeRate, raw TRY and exposes compact personnel summary', () {
      final visit = ServiceVisit(
        id: 11,
        customerId: 1,
        serviceCode: 'SRV260929-000011',
        scheduledDate: DateTime(2026, 9, 29, 14, 0),
        status: 'completed',
        laborAmountUsd: 0,
        laborAmount: 0,
        vatRate: 0,
        materialTotalUsd: 17.50,
        materialTotal: 856.63,
        vatTotalUsd: 0,
        vatTotal: 0,
        grandTotalUsd: 17.50,
        grandTotal: 856.63,
        exchangeRate: 48.95,
        exchangeRateDate: DateTime(2026, 9, 29),
        exchangeRateSource: 'TCMB',
        createdAt: DateTime(2026, 9, 29),
        items: const [
          ServiceVisitItem(
            productCode: 'SRV-01',
            materialName: 'Servis İşlemi',
            quantity: 1,
            unitPriceUsd: 17.50,
            unitPrice: 856.63,
            totalPriceUsd: 17.50,
            totalPrice: 856.63,
          ),
        ],
      );

      expect(visit.grandTotalUsd, 17.50);
      expect(visit.exchangeRate, 48.95);
      expect(visit.grandTotal, 856.63);
      expect(visit.internalPricing.formattedSourceUsd, 'Kaynak: 17,50 USD');
      expect(visit.internalPricing.formattedExchangeRate, 'Kur: 48,95');
      expect(visit.internalPricing.formattedCustomerTl, 'Müşteri: 850 TL');
    });

    testWidgets('Reopening a saved visit in VisitFormScreen preserves snapshot rate and customer TL total even if cached rate changed', (tester) async {
      SharedPreferences.setMockInitialValues({
        'cached_usd_try_rate': jsonEncode({
          'base_currency': 'USD',
          'quote_currency': 'TRY',
          'rate': 65.00,
          'rate_date': '2026-09-30T00:00:00.000',
          'source': 'TCMB',
        }),
      });
      await Storage.init();

      final savedVisit = ServiceVisit(
        id: 12,
        customerId: 1,
        serviceCode: 'SRV260929-000012',
        scheduledDate: DateTime(2026, 9, 29, 14, 0),
        status: 'completed',
        chargeType: 'warranty',
        laborAmountUsd: 0,
        laborAmount: 0,
        vatRate: 0,
        materialTotalUsd: 17.50,
        materialTotal: 856.63,
        vatTotalUsd: 0,
        vatTotal: 0,
        grandTotalUsd: 17.50,
        grandTotal: 856.63,
        exchangeRate: 48.95,
        exchangeRateDate: null,
        exchangeRateSource: 'TCMB',
        createdAt: DateTime(2026, 9, 29),
        items: const [
          ServiceVisitItem(
            productCode: 'SRV-01',
            materialName: 'Servis İşlemi',
            quantity: 1,
            unitPriceUsd: 17.50,
            unitPrice: 856.63,
            totalPriceUsd: 17.50,
            totalPrice: 856.63,
          ),
        ],
      );

      final customer = Customer(
        id: 1,
        fullName: 'Müşteri A.Ş.',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<VisitProvider>.value(
              value: _TestVisitProvider([savedVisit]),
            ),
            ChangeNotifierProvider<CustomerProvider>.value(
              value: _TestCustomerProvider([customer]),
            ),
            ChangeNotifierProvider<ProductProvider>.value(
              value: _TestProductProvider(const []),
            ),
          ],
          child: const MaterialApp(
            home: VisitFormScreen(visitId: 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kaynak: 17,50 USD'), findsWidgets);
      expect(find.text('Kur: 48,95'), findsWidgets);
      expect(find.text('Müşteri: 850 TL'), findsWidgets);
      expect(find.text('850 TL'), findsWidgets);
      expect(find.text('Kur: 65,00'), findsNothing);
    });

    test('ServiceVisit parses chargeType and resolves Turkish labels', () {
      final visit = ServiceVisit.fromJson({
        'id': 2,
        'customer_id': 1,
        'service_code': 'SRV260927-000002',
        'scheduled_date': '2026-09-27T10:00:00Z',
        'status': 'completed',
        'charge_type': 'warranty',
        'labor_amount_usd': 0,
        'labor_amount': 0,
        'vat_rate': 20,
        'material_total_usd': 0,
        'material_total': 0,
        'vat_total_usd': 0,
        'vat_total': 0,
        'grand_total_usd': 0,
        'grand_total': 0,
        'base_currency': 'USD',
        'display_currency': 'TRY',
        'created_at': '2026-09-27T10:00:00Z',
        'items': const [],
      });

      expect(visit.chargeType, 'warranty');
      expect(visit.chargeTypeLabel, 'Garanti');
      expect(visit.statusLabel, 'Tamamlandı');
    });
  });
}
