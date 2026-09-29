import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:teklif_pro/models/visit.dart';
import 'package:teklif_pro/services/visit_document_service.dart';

/// TP-019D: servisin tek gerçek bedeli backend'in sakladığı final TL'dir.
/// PDF, detay ve cari aynı sayıyı kullanır.
ServiceVisit _visit({
  required double grandTotal,
  String chargeType = 'paid',
  double vatRate = 0,
}) => ServiceVisit(
  id: 1,
  customerId: 1,
  serviceCode: 'SRV-1',
  scheduledDate: DateTime(2026, 9, 30),
  status: 'completed',
  chargeType: chargeType,
  laborAmountUsd: 0,
  laborAmount: 0,
  vatRate: vatRate,
  materialTotalUsd: 22.98,
  materialTotal: 873.24,
  vatTotalUsd: 0,
  vatTotal: 0,
  grandTotalUsd: 22.98,
  grandTotal: grandTotal,
  exchangeRate: 38,
  createdAt: DateTime(2026, 9, 30),
  items: const [
    ServiceVisitItem(
      productCode: 'v075|genel|poe-switch-4p2|e662c9a1b2',
      materialName: 'Kamera adaptörü',
      quantity: 3,
      unitPriceUsd: 7.66,
      unitPrice: 291.08,
      totalPriceUsd: 22.98,
      totalPrice: 873.24,
    ),
  ],
);

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test('kayıtlı final tutar (backend grand_total) esas alınır', () {
    final visit = _visit(grandTotal: 850);
    expect(visit.customerPricing.grandTotalTl, 850);
    expect(visit.payableTotalTl, 850);
    expect(VisitDocumentService.summaryRows(visit), [
      ('Toplam Servis Bedeli', '850 TL'),
    ]);
  });

  test('eski ham kayıt (50 katı değil) yerel kuralla 850 TL olur', () {
    final visit = _visit(grandTotal: 873.24);
    expect(visit.customerPricing.subtotalTl, 873);
    expect(visit.payableTotalTl, 850);
  });

  test('garanti servisinde belge ve cari 0 TL; kapsam notu yazılır', () {
    final visit = _visit(grandTotal: 850, chargeType: 'warranty');
    expect(visit.payableTotalTl, 0);
    expect(VisitDocumentService.summaryRows(visit).single.$2, '0 TL');
    expect(
      VisitDocumentService.conditionLines(visit).first,
      'Garanti kapsamında ücretlendirilmez.',
    );
  });

  test('müşteri belgesinde dahili SKU, USD ve yuvarlama yok', () {
    final texts = VisitDocumentService.collectDocumentVisibleStrings(
      visit: _visit(grandTotal: 850),
      customer: null,
      user: null,
    ).join(' | ');
    for (final hidden in ['v075|', 'USD', 'Yuvarlama', '873', '291', 'Kur']) {
      expect(texts.contains(hidden), isFalse, reason: hidden);
    }
    expect(texts.contains('850 TL'), isTrue);
  });
}
