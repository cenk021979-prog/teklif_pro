import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/models/visit.dart';
import 'package:teklif_pro/services/visit_document_service.dart';

/// TP-021: Flutter önizlemesi backend `price_service_v2` ile aynı sayıyı verir;
/// kayıtlı v2 serviste ekran/PDF sunucunun kesinleştirdiği tutarı kullanır.
void main() {
  group('ServicePricingV2.compute (backend ile aynı örnekler)', () {
    test('yalnız işçilik: 2500 + %20 KDV = 3000', () {
      final p = ServicePricingV2.compute(
        lines: const [],
        laborBaseTry: 2500,
        serviceDiscountRate: 0,
        materialDiscountRate: 0,
      );
      expect(
        [p.laborTl, p.vatTl, p.subtotalTl, p.grandTotalTl],
        [2500, 500, 3000, 3000],
      );
    });

    test('indirimler ayrı ve bir kez: 3456 → 3450', () {
      final p = ServicePricingV2.compute(
        lines: const [(2, 349.60)],
        laborBaseTry: 2500,
        serviceDiscountRate: 10,
        materialDiscountRate: 10,
      );
      expect(p.lineUnitsTl, [350]);
      expect(
        [p.materialSubtotalTl, p.materialDiscountTl, p.materialTl],
        [700, 70, 630],
      );
      expect([p.laborBaseTl, p.laborDiscountTl, p.laborTl], [2500, 250, 2250]);
      expect([p.vatTl, p.subtotalTl, p.grandTotalTl], [576, 3456, 3450]);
    });

    test(
      'FIX01: 1.1126 USD, %9 iskonto, kur 40, 100 adet, işçilik 2500 → 7900',
      () {
        // Net birim backend gibi 4 ondalığa yuvarlanır: 1.1126 × 0.91 = 1.0125;
        // 1.0125 × 40 = 40.5 → 41 TL. (Yuvarlanmamış 40.4986 → 40 TL ile 7800 çıkardı.)
        // Formun kullandığı yardımcı doğrudan sınanır (yuvarlanmış sabit verilmez).
        final net = ServicePricingV2.unitNet(1.1126, 9);
        expect(net, 1.0125);
        expect(ServicePricingV2.unitNet(2.5, 0), 2.5);
        expect(ServicePricingV2.unitNet(0.33335, 0), 0.3334);
        final p = ServicePricingV2.compute(
          lines: [(100, net * 40)],
          laborBaseTry: 2500,
          serviceDiscountRate: 0,
          materialDiscountRate: 0,
        );
        expect(
          [p.lineUnitsTl, p.materialTl, p.vatTl, p.grandTotalTl],
          [
            [41],
            4100,
            1320,
            7900,
          ],
        );
      },
    );

    test(
      '%100 indirim sıfırlar, negatif olmaz; geçersiz oran sıkıştırılır',
      () {
        final full = ServicePricingV2.compute(
          lines: const [(1, 100)],
          laborBaseTry: 2500,
          serviceDiscountRate: 100,
          materialDiscountRate: 100,
        );
        expect(full.grandTotalTl, 0);
        final over = ServicePricingV2.compute(
          lines: const [(1, 100)],
          laborBaseTry: 0,
          serviceDiscountRate: 0,
          materialDiscountRate: 150,
        );
        expect(over.materialTl, 0);
      },
    );
  });

  Map<String, dynamic> v2Json({String chargeType = 'free'}) => {
    'id': 9,
    'customer_id': 1,
    'service_code': 'SRV261005-000009',
    'scheduled_date': '2026-10-05T10:00:00Z',
    'actual_date': '2026-10-05T10:00:00Z',
    'status': 'completed',
    'charge_type': chargeType,
    'technician_name': 'cenk',
    'technician_user_id': 1,
    'labor_amount_usd': 0,
    'labor_amount': 0,
    'vat_rate': 20,
    'material_total_usd': 0,
    'material_total': 400,
    'vat_total_usd': 0,
    'vat_total': 80,
    'grand_total_usd': 0,
    'grand_total': 500,
    'created_at': '2026-10-05T10:00:00Z',
    'pricing_version': 2,
    'labor_amount_try': 0,
    'material_subtotal_try': 400,
    'items': [
      {
        'id': 1,
        'material_name': 'Patch cord',
        'quantity': 4,
        'unit_price_usd': 0,
        'unit_price': 100,
        'total_price_usd': 0,
        'total_price': 400,
        'price_currency': 'TRY',
        'unit_list_price': 100,
        'discount_rate': 0,
        'unit_net_price': 100,
      },
    ],
  };

  test(
    'kayıtlı v2: tutarlar yeniden hesaplanmaz, sunucudaki final kullanılır',
    () {
      final visit = ServiceVisit.fromJson(v2Json());
      expect(visit.isV2, isTrue);
      final pricing = visit.customerPricing;
      expect(pricing.materialTotalTl, 400);
      expect(pricing.vatTotalTl, 80);
      expect(pricing.grandTotalTl, 500);
      expect(pricing.roundingDeltaTl, 20);
      expect(pricing.items.single.unitPriceTl, 100);
    },
  );

  test(
    'ücretsiz v2 servis: işçilik 0 ama malzeme tahsil edilir ve PDF yazar',
    () {
      final visit = ServiceVisit.fromJson(v2Json());
      expect(visit.isChargeable, isTrue);
      expect(visit.payableTotalTl, 500);
      final lines = VisitDocumentService.conditionLines(visit);
      expect(lines.first, contains('işçiliği ücretsizdir'));
      expect(lines.any((l) => l.contains('ücretlendirilmez')), isFalse);
    },
  );

  test('v1 kural değişmedi: ücretsiz eski servis 0 TL', () {
    final json = v2Json()..['pricing_version'] = 1;
    final visit = ServiceVisit.fromJson(json);
    expect(visit.isChargeable, isFalse);
    expect(visit.payableTotalTl, 0);
  });
}
