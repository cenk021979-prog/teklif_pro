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
import 'package:teklif_pro/providers/auth_provider.dart';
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

  group(
    'TP-015B.2.1 — 1. Rounding Tests (roundToNearest50TL & formatCustomerTl)',
    () {
      test('roundToNearest50TL follows half-up 50 TL rounding rules', () {
        expect(roundToNearest50TL(873), 850);
        expect(roundToNearest50TL(880), 900);
        expect(roundToNearest50TL(875), 900);
        expect(roundToNearest50TL(1024), 1000);
        expect(roundToNearest50TL(1026), 1050);
        expect(roundToNearest50TL(0), 0);
      });

      test(
        'formatCustomerTl and formatSignedCustomerTl format whole TL without kuruş',
        () {
          expect(formatCustomerTl(850), '850 TL');
          expect(formatCustomerTl(1250), '1.250 TL');
          expect(formatCustomerTl(12450), '12.450 TL');
          expect(formatCustomerTl(850).contains(',00'), isFalse);
          expect(formatSignedCustomerTl(-23), '-23 TL');
          expect(formatSignedCustomerTl(20), '+20 TL');
          expect(formatSignedCustomerTl(0), '0 TL');
        },
      );
    },
  );

  group(
    'TP-015B.2.1 — 2. Non-Mutating Rounding Scenarios (Material, Qty 3, Labor, VAT, Zero)',
    () {
      test(
        'yalnız malzeme ve adet 3 senaryolarında satır matematiği bozulmaz, yuvarlama ayrı satırda gösterilir',
        () {
          // 3 x 100 TL = 300 TL (yuvarlama farkı 0 -> Yuvarlama satırı gizli)
          final exactVisit = ServiceVisit(
            id: 100,
            customerId: 1,
            serviceCode: 'SRV-EXACT-300',
            scheduledDate: DateTime(2026, 3, 24),
            status: 'completed',
            laborAmountUsd: 0,
            laborAmount: 0,
            vatRate: 0,
            materialTotalUsd: 7.5,
            materialTotal: 300,
            vatTotalUsd: 0,
            vatTotal: 0,
            grandTotalUsd: 7.5,
            grandTotal: 300,
            exchangeRate: 40,
            createdAt: DateTime(2026, 3, 24),
            items: const [
              ServiceVisitItem(
                productCode: 'PRD-100',
                materialName: 'Konnektör',
                quantity: 3,
                unitPriceUsd: 2.5,
                unitPrice: 100,
                totalPriceUsd: 7.5,
                totalPrice: 300,
              ),
            ],
          );

          final exactPricing = exactVisit.customerPricing;
          expect(exactPricing.items.single.unitPriceTl, 100);
          expect(exactPricing.items.single.totalPriceTl, 300);
          expect(
            exactPricing.items.single.quantity *
                exactPricing.items.single.unitPriceTl,
            exactPricing.items.single.totalPriceTl,
          );
          expect(exactPricing.materialTotalTl, 300);
          expect(exactPricing.subtotalTl, 300);
          expect(exactPricing.roundingDeltaTl, 0);
          expect(exactPricing.hasRoundingAdjustment, isFalse);
          expect(exactPricing.grandTotalTl, 300);

          final exactRows = VisitDocumentService.summaryRows(exactVisit);
          expect(exactRows.any((r) => r.$1 == 'Yuvarlama'), isFalse);
          expect(exactRows.last.$1, 'Toplam Servis Bedeli');
          expect(exactRows.last.$2, '300 TL');

          // 3 x 291 TL = 873 TL -> Ara Toplam 873 TL, Yuvarlama -23 TL, Ödenecek 850 TL
          final materialOnlyVisit = ServiceVisit(
            id: 101,
            customerId: 1,
            serviceCode: 'SRV-MAT-873',
            scheduledDate: DateTime(2026, 3, 24),
            status: 'completed',
            laborAmountUsd: 0,
            laborAmount: 0,
            vatRate: 0,
            materialTotalUsd: 22.97,
            materialTotal: 873,
            vatTotalUsd: 0,
            vatTotal: 0,
            grandTotalUsd: 22.97,
            grandTotal: 873,
            exchangeRate: 38,
            createdAt: DateTime(2026, 3, 24),
            items: const [
              ServiceVisitItem(
                productCode: 'PRD-291',
                materialName: 'Kamera adaptörü',
                quantity: 3,
                unitPriceUsd: 7.66,
                unitPrice: 291,
                totalPriceUsd: 22.97,
                totalPrice: 873,
              ),
            ],
          );

          final matPricing = materialOnlyVisit.customerPricing;
          expect(matPricing.items.single.unitPriceTl, 291);
          expect(matPricing.items.single.totalPriceTl, 873);
          expect(
            matPricing.items.single.quantity *
                matPricing.items.single.unitPriceTl,
            matPricing.items.single.totalPriceTl,
          );
          expect(matPricing.materialTotalTl, 873);
          expect(matPricing.laborAmountTl, 0);
          expect(matPricing.vatTotalTl, 0);
          expect(matPricing.subtotalTl, 873);
          expect(matPricing.roundingDeltaTl, -23);
          expect(matPricing.formattedRoundingDeltaTl, '-23 TL');
          expect(matPricing.grandTotalTl, 850);
          expect(matPricing.formattedGrandTotalTl, '850 TL');

          final matRows = VisitDocumentService.summaryRows(materialOnlyVisit);
          expect(
            matRows.map((r) => '${r.$1}: ${r.$2}').toList(),
            // TP-019D: müşteri belgesinde yalnız final servis bedeli.
            equals(['Toplam Servis Bedeli: 850 TL']),
          );
        },
      );

      test(
        'yalnız işçilik, malzeme + işçilik, KDV > 0 ve 0 -> 0 senaryolarında hiçbir kalem yuvarlama farkını yutmaz',
        () {
          // 1. Yalnız işçilik: 875 TL -> 900 TL (+25 TL yuvarlama, işçilik 875 TL kalır)
          final laborOnlyVisit = ServiceVisit(
            id: 102,
            customerId: 1,
            serviceCode: 'SRV-LAB-875',
            scheduledDate: DateTime(2026, 3, 24),
            status: 'completed',
            laborAmountUsd: 25,
            laborAmount: 875,
            vatRate: 0,
            materialTotalUsd: 0,
            materialTotal: 0,
            vatTotalUsd: 0,
            vatTotal: 0,
            grandTotalUsd: 25,
            grandTotal: 875,
            exchangeRate: 35,
            createdAt: DateTime(2026, 3, 24),
            items: const [],
          );
          final laborPricing = laborOnlyVisit.customerPricing;
          expect(laborPricing.materialTotalTl, 0);
          expect(laborPricing.laborAmountTl, 875);
          expect(laborPricing.subtotalTl, 875);
          expect(laborPricing.roundingDeltaTl, 25);
          expect(laborPricing.formattedRoundingDeltaTl, '+25 TL');
          expect(laborPricing.grandTotalTl, 900);

          // 2. Malzeme + İşçilik: 600 + 280 = 880 TL -> +20 TL yuvarlama -> 900 TL
          final combinedVisit = ServiceVisit(
            id: 103,
            customerId: 1,
            serviceCode: 'SRV-COMB-880',
            scheduledDate: DateTime(2026, 3, 24),
            status: 'completed',
            laborAmountUsd: 7,
            laborAmount: 280,
            vatRate: 0,
            materialTotalUsd: 15,
            materialTotal: 600,
            vatTotalUsd: 0,
            vatTotal: 0,
            grandTotalUsd: 22,
            grandTotal: 880,
            exchangeRate: 40,
            createdAt: DateTime(2026, 3, 24),
            items: const [
              ServiceVisitItem(
                materialName: 'Kablo',
                quantity: 2,
                unitPriceUsd: 7.5,
                unitPrice: 300,
                totalPriceUsd: 15,
                totalPrice: 600,
              ),
            ],
          );
          final combinedPricing = combinedVisit.customerPricing;
          expect(combinedPricing.materialTotalTl, 600);
          expect(combinedPricing.laborAmountTl, 280);
          expect(combinedPricing.subtotalTl, 880);
          expect(combinedPricing.roundingDeltaTl, 20);
          expect(combinedPricing.formattedRoundingDeltaTl, '+20 TL');
          expect(combinedPricing.grandTotalTl, 900);

          // 3. KDV > 0: Malzeme 500 + İşçilik 228 = 728, %20 KDV = 146, Ara Toplam = 874 -> -24 TL -> 850 TL
          final vatVisit = ServiceVisit(
            id: 104,
            customerId: 1,
            serviceCode: 'SRV-VAT-874',
            scheduledDate: DateTime(2026, 3, 24),
            status: 'completed',
            laborAmountUsd: 5.7,
            laborAmount: 228,
            vatRate: 20,
            materialTotalUsd: 12.5,
            materialTotal: 500,
            vatTotalUsd: 3.64,
            vatTotal: 145.6,
            grandTotalUsd: 21.84,
            grandTotal: 873.6,
            exchangeRate: 40,
            createdAt: DateTime(2026, 3, 24),
            items: const [
              ServiceVisitItem(
                materialName: 'Adaptör',
                quantity: 2,
                unitPriceUsd: 6.25,
                unitPrice: 250,
                totalPriceUsd: 12.5,
                totalPrice: 500,
              ),
            ],
          );
          final vatPricing = vatVisit.customerPricing;
          expect(vatPricing.materialTotalTl, 500);
          expect(vatPricing.laborAmountTl, 228);
          expect(vatPricing.vatTotalTl, 146);
          expect(vatPricing.subtotalTl, 874);
          expect(vatPricing.roundingDeltaTl, -24);
          expect(vatPricing.grandTotalTl, 850);

          // 4. Ücretsiz servis (0 -> 0, Yuvarlama satırı gizli)
          final freeVisit = ServiceVisit(
            id: 105,
            customerId: 1,
            serviceCode: 'SRV-FREE-0',
            scheduledDate: DateTime(2026, 3, 24),
            status: 'completed',
            chargeType: 'warranty',
            laborAmountUsd: 0,
            laborAmount: 0,
            vatRate: 0,
            materialTotalUsd: 0,
            materialTotal: 0,
            vatTotalUsd: 0,
            vatTotal: 0,
            grandTotalUsd: 0,
            grandTotal: 0,
            createdAt: DateTime(2026, 3, 24),
            items: const [],
          );
          final freePricing = freeVisit.customerPricing;
          expect(freePricing.subtotalTl, 0);
          expect(freePricing.roundingDeltaTl, 0);
          expect(freePricing.hasRoundingAdjustment, isFalse);
          expect(freePricing.grandTotalTl, 0);
          expect(
            VisitDocumentService.summaryRows(
              freeVisit,
            ).any((r) => r.$1 == 'Yuvarlama'),
            isFalse,
          );
        },
      );
    },
  );

  group(
    'TP-015B.2.1 — 3. Customer Presentation Tests (PDF & Customer Summary)',
    () {
      test(
        'VisitDocumentService and customerPricing contain only whole TL, no USD/rate/kuruş, and keep item-total math consistent',
        () async {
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
          expect(pricing.materialTotalTl, 3800);
          expect(pricing.laborAmountTl, 1140);
          expect(pricing.vatTotalTl, 988);
          expect(pricing.subtotalTl, 5928);
          expect(pricing.roundingDeltaTl, 22);
          expect(pricing.formattedRoundingDeltaTl, '+22 TL');
          expect(pricing.grandTotalTl, 5950);
          expect(pricing.formattedGrandTotalTl, '5.950 TL');
          expect(
            pricing.items.fold<int>(0, (sum, item) => sum + item.totalPriceTl),
            pricing.materialTotalTl,
          );
          expect(
            pricing.materialTotalTl +
                pricing.laborAmountTl +
                pricing.vatTotalTl,
            pricing.subtotalTl,
          );
          expect(
            pricing.subtotalTl + pricing.roundingDeltaTl,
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

          final customerTexts =
              VisitDocumentService.collectDocumentVisibleStrings(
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
          // TP-019D: kod, birim/satır tutarı, ara toplam, KDV ve yuvarlama
          // müşteri belgesinde yok; yalnız final servis bedeli.
          for (final hidden in [
            'PRD-001',
            '1.900 TL',
            '3.800 TL',
            '1.140 TL',
            '988 TL',
            '5.928 TL',
            '+22 TL',
            'Yuvarlama',
            'Ara Toplam',
            'KDV (TL)',
            'Birim TL',
            'Toplam TL',
            'Kod',
          ]) {
            expect(customerTexts.contains(hidden), isFalse, reason: hidden);
          }
          expect(customerTexts.contains('Toplam Servis Bedeli'), isTrue);
          expect(customerTexts.contains('5.950 TL'), isTrue);
          expect(customerTexts.contains('Filtre temizlendi.'), isTrue);
          expect(customerTexts.contains('KDV dahildir'), isTrue);

          final bytes = await VisitDocumentService.buildVisitPdf(
            visit: visit,
            customer: customer,
            user: user,
          );

          expect(bytes, isNotEmpty);
          expect(String.fromCharCodes(bytes.take(4)), '%PDF');
        },
      );

      testWidgets(
        'VisitDetailScreen shows integer TL summary, shows Yuvarlama only when non-zero, and hides USD/exchange rate from customer view',
        (tester) async {
          final visitWithRounding = ServiceVisit(
            id: 10,
            customerId: 1,
            serviceCode: 'SRV260929-000010',
            scheduledDate: DateTime(2026, 9, 29, 14, 0),
            status: 'completed',
            customerCompanyName: 'Müşteri A.Ş.',
            laborAmountUsd: 0,
            laborAmount: 0,
            vatRate: 0,
            materialTotalUsd: 22.97,
            materialTotal: 873,
            vatTotalUsd: 0,
            vatTotal: 0,
            grandTotalUsd: 22.97,
            grandTotal: 873,
            exchangeRate: 38.0,
            exchangeRateDate: DateTime(2026, 9, 29),
            exchangeRateSource: 'TCMB',
            createdAt: DateTime(2026, 9, 29),
            items: const [
              ServiceVisitItem(
                productCode: 'SRV-01',
                materialName: 'Kamera Bakım Servisi',
                quantity: 3,
                unitPriceUsd: 7.66,
                unitPrice: 291,
                totalPriceUsd: 22.97,
                totalPrice: 873,
              ),
            ],
          );

          final exactVisit = ServiceVisit(
            id: 11,
            customerId: 1,
            serviceCode: 'SRV260929-000011',
            scheduledDate: DateTime(2026, 9, 29, 14, 0),
            status: 'completed',
            customerCompanyName: 'Müşteri A.Ş.',
            laborAmountUsd: 0,
            laborAmount: 0,
            vatRate: 0,
            materialTotalUsd: 7.5,
            materialTotal: 300,
            vatTotalUsd: 0,
            vatTotal: 0,
            grandTotalUsd: 7.5,
            grandTotal: 300,
            exchangeRate: 40.0,
            exchangeRateDate: DateTime(2026, 9, 29),
            exchangeRateSource: 'TCMB',
            createdAt: DateTime(2026, 9, 29),
            items: const [
              ServiceVisitItem(
                productCode: 'SRV-02',
                materialName: 'Konnektör Seti',
                quantity: 3,
                unitPriceUsd: 2.5,
                unitPrice: 100,
                totalPriceUsd: 7.5,
                totalPrice: 300,
              ),
            ],
          );

          final customer = Customer(id: 1, fullName: 'Müşteri A.Ş.');

          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>(
                  create: (_) => AuthProvider(),
                ),
                ChangeNotifierProvider<VisitProvider>.value(
                  value: _TestVisitProvider([visitWithRounding, exactVisit]),
                ),
                ChangeNotifierProvider<CustomerProvider>.value(
                  value: _TestCustomerProvider([customer]),
                ),
              ],
              child: const MaterialApp(home: VisitDetailScreen(visitId: 10)),
            ),
          );
          await tester.pumpAndSettle();

          final renderedTexts = tester
              .widgetList<Text>(find.byType(Text))
              .map((t) => t.data ?? '')
              .where((s) => s.isNotEmpty)
              .toList();
          final joined = renderedTexts.join(' | ');

          // TP-019D: yuvarlama satırı ve kalem TL tutarları yok; tek final.
          expect(joined.contains('291 TL'), isFalse);
          expect(joined.contains('Yuvarlama'), isFalse);
          expect(joined.contains('-23 TL'), isFalse);
          expect(joined.contains('Hesaplanan 873 TL'), isTrue);
          expect(joined.contains('850 TL'), isTrue);
          expect(joined.contains('SRV-01'), isFalse);
          expect(joined.contains('USD'), isFalse);
          expect(joined.contains(r'$'), isFalse);
          expect(joined.contains('USD/TRY'), isFalse);
          expect(joined.contains('TCMB'), isFalse);
          expect(joined.contains('Kur Tarihi'), isFalse);
          expect(joined.contains(',00'), isFalse);

          // Now pump exactVisit (roundingDeltaTl == 0 -> Yuvarlama hidden)
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>(
                  create: (_) => AuthProvider(),
                ),
                ChangeNotifierProvider<VisitProvider>.value(
                  value: _TestVisitProvider([visitWithRounding, exactVisit]),
                ),
                ChangeNotifierProvider<CustomerProvider>.value(
                  value: _TestCustomerProvider([customer]),
                ),
              ],
              child: const MaterialApp(home: VisitDetailScreen(visitId: 11)),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Yuvarlama'), findsNothing);
          expect(find.text('300 TL'), findsWidgets);
        },
      );
    },
  );

  group('TP-LOCAL-003 — uzun not ve malzeme tablosu sayfalama', () {
    ServiceVisit longVisit({
      required int itemCount,
      required String technicianNotes,
      required String notes,
      String? serviceResult,
      String? resultNote,
    }) => ServiceVisit(
      id: 300,
      customerId: 1,
      serviceCode: 'SRV-LONG-300',
      scheduledDate: DateTime(2026, 10, 5, 10),
      status: 'completed',
      customerCompanyName: 'Uzun Not Ltd',
      technicianName: 'Teknisyen 1',
      laborAmountUsd: 0,
      laborAmount: 1000,
      vatRate: 20,
      materialTotalUsd: 0,
      materialTotal: itemCount * 100.0,
      vatTotalUsd: 0,
      vatTotal: (1000 + itemCount * 100.0) * 0.2,
      grandTotalUsd: 0,
      grandTotal: (1000 + itemCount * 100.0) * 1.2,
      technicianNotes: technicianNotes,
      notes: notes,
      serviceResult: serviceResult,
      resultNote: resultNote,
      createdAt: DateTime(2026, 10, 5),
      items: [
        for (var i = 1; i <= itemCount; i++)
          ServiceVisitItem(
            materialName: 'Malzeme $i ${'uzun açıklama ' * (i % 4)}',
            quantity: 1,
            unitPriceUsd: 0,
            unitPrice: 100,
            totalPriceUsd: 0,
            totalPrice: 100,
          ),
      ],
    );

    final customer = Customer(id: 1, fullName: 'Uzun Not Ltd');
    final user = User(id: 1, email: 'info@example.com', fullName: 'John Doe');

    test(
      'service result labels, historical null, and long result note appear in PDF',
      () async {
        for (final entry in ServiceVisit.serviceResultLabels.entries) {
          final visit = longVisit(
            itemCount: 1,
            technicianNotes: 'Short work note',
            notes: '',
            serviceResult: entry.key,
            resultNote: 'Short result explanation',
          );
          final texts = VisitDocumentService.collectDocumentVisibleStrings(
            visit: visit,
            customer: customer,
            user: user,
          );
          expect(texts, contains('Servis Sonucu'));
          expect(texts, contains(entry.value));
          expect(texts, contains('Sonu\u00e7 A\u00e7\u0131klamas\u0131'));
          expect(texts, contains('Short result explanation'));
        }

        final historical = longVisit(
          itemCount: 1,
          technicianNotes: 'Short work note',
          notes: '',
        );
        final historicalTexts =
            VisitDocumentService.collectDocumentVisibleStrings(
              visit: historical,
              customer: customer,
              user: user,
            );
        expect(historicalTexts, isNot(contains('Servis Sonucu')));
        expect(
          historicalTexts,
          isNot(contains('Sonu\u00e7 A\u00e7\u0131klamas\u0131')),
        );

        final longResultNote = List.generate(
          36,
          (i) =>
              'Step ${i + 1}: inspected the unit, recorded the measured value, and confirmed the repair.',
        ).join('\n');
        final resultVisit = longVisit(
          itemCount: 1,
          technicianNotes: 'Short work note',
          notes: '',
          serviceResult: 'done',
          resultNote: longResultNote,
        );
        final visible = VisitDocumentService.collectDocumentVisibleStrings(
          visit: resultVisit,
          customer: customer,
          user: user,
        );
        expect(visible, contains(longResultNote));
        final pdfWithResult = await VisitDocumentService.buildVisitPdf(
          visit: resultVisit,
          customer: customer,
          user: user,
        );
        final pdfWithoutResult = await VisitDocumentService.buildVisitPdf(
          visit: historical,
          customer: customer,
          user: user,
        );
        expect(String.fromCharCodes(pdfWithResult.take(4)), '%PDF');
        expect(pdfWithResult.length, greaterThan(pdfWithoutResult.length));
      },
    );

    test(
      'uzun teknisyen/müşteri notu ve 80 kalem metni kırpılmadan belgeye '
      'girer; PDF üretimi tek sayfaya sığdırma varsayımı olmadan tamamlanır',
      () async {
        final techNotes = [
          for (var i = 1; i <= 30; i++)
            '$i. adım: pano kontrol edildi, ölçüm değerleri kaydedildi, '
                'gevşek bağlantılar sıkıldı ve cihaz yeniden başlatıldı.',
        ].join('\n');
        final customerNotes = [
          for (var i = 1; i <= 8; i++)
            'Müşteri notu $i: arıza yalnızca akşam saatlerinde oluşuyor.',
        ].join('\n');
        final visit = longVisit(
          itemCount: 80,
          technicianNotes: techNotes,
          notes: customerNotes,
        );

        final texts = VisitDocumentService.collectDocumentVisibleStrings(
          visit: visit,
          customer: customer,
          user: user,
        );
        expect(texts, contains(techNotes));
        expect(texts, contains(customerNotes));
        final itemName = RegExp(r'^Malzeme \d+(\s|$)');
        expect(texts.where(itemName.hasMatch).length, 80);
        expect(texts.any(RegExp(r'^Malzeme 80\b').hasMatch), isTrue);
        // Tutarlar yalnız son satırda; uzun içerik fiyat sızdırmaz.
        expect(texts.where((t) => t.endsWith(' TL')).length, 1);

        final short = await VisitDocumentService.buildVisitPdf(
          visit: longVisit(itemCount: 1, technicianNotes: 'Kısa', notes: ''),
          customer: customer,
          user: user,
        );
        final long = await VisitDocumentService.buildVisitPdf(
          visit: visit,
          customer: customer,
          user: user,
        );
        expect(String.fromCharCodes(long.take(4)), '%PDF');
        expect(String.fromCharCodes(long.skip(long.length - 8)), contains('%%EOF'));
        // 80 satır + uzun notlar kısa belgeden belirgin biçimde çok içerik taşır
        // (sayfa sayısı/görsel düzen bu testte doğrulanmaz; render üretilmedi).
        expect(long.length, greaterThan(short.length));
      },
    );
  });

  group(
    'TP-015B.2.1 — 4. Internal Presentation & Exchange Rate Snapshot Persistence',
    () {
      test(
        'ServiceVisit preserves internal USD, exchangeRate, raw TRY and exposes compact personnel summary',
        () {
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
          expect(visit.customerPricing.subtotalTl, 857);
          expect(visit.customerPricing.roundingDeltaTl, -7);
          expect(visit.customerPricing.grandTotalTl, 850);
          expect(visit.internalPricing.formattedSourceUsd, 'Kaynak: 17,50 USD');
          expect(visit.internalPricing.formattedExchangeRate, 'Kur: 48,95');
          expect(visit.internalPricing.formattedCustomerTl, 'Müşteri: 850 TL');
        },
      );

      testWidgets(
        'Reopening a saved visit in VisitFormScreen preserves snapshot rate and customer TL total even if cached rate changed',
        (tester) async {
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

          final customer = Customer(id: 1, fullName: 'Müşteri A.Ş.');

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
              child: const MaterialApp(home: VisitFormScreen(visitId: 12)),
            ),
          );
          await tester.pumpAndSettle();

          // TP-019C: iç hesap tek satırda; müşteriye giden tek sayı final
          // servis bedeli. Yuvarlama farkı ayrı satır olarak görünmez.
          expect(find.text('Kur 48,95'), findsOneWidget);
          expect(find.text('Hesaplanan 857 TL'), findsOneWidget);
          expect(
            tester
                .widget<Text>(find.byKey(const ValueKey('visit_final_total')))
                .data,
            '850 TL',
          );
          expect(find.text('-7 TL'), findsNothing);
          expect(find.textContaining('65,00'), findsNothing);
        },
      );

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
    },
  );
}
