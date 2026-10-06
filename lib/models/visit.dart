import 'package:intl/intl.dart';

import '../core/quantity_format.dart';
import 'product.dart';

final NumberFormat _customerTlFormat = NumberFormat('#,##0', 'tr_TR');
final NumberFormat _internalDecimalFormat = NumberFormat('#,##0.00', 'tr_TR');

/// Rounds a service TL amount to the nearest 50 TL (half-up at 25 TL).
int roundToNearest50TL(num amount) {
  final value = amount.toDouble();
  if (value == 0) return 0;
  if (value < 0) return -roundToNearest50TL(-value);
  return ((value + 25.0 + 1e-9) / 50.0).floor() * 50;
}

/// Formats a customer-facing service TL amount without kuruş (e.g. `850 TL`, `1.250 TL`).
String formatCustomerTl(num amount, {String symbol = 'TL'}) {
  final rounded = amount.round();
  return '${_customerTlFormat.format(rounded)} $symbol';
}

/// Formats a signed customer-facing TL adjustment without kuruş (e.g. `-23 TL`, `+20 TL`).
String formatSignedCustomerTl(int deltaAmount, {String symbol = 'TL'}) {
  if (deltaAmount > 0) {
    return '+${_customerTlFormat.format(deltaAmount)} $symbol';
  }
  if (deltaAmount < 0) {
    return '-${_customerTlFormat.format(deltaAmount.abs())} $symbol';
  }
  return '0 $symbol';
}

class ServiceVisitCustomerItemPricing {
  final String? productCode;
  final String materialName;
  final double quantity;
  final int unitPriceTl;
  final int totalPriceTl;

  const ServiceVisitCustomerItemPricing({
    this.productCode,
    required this.materialName,
    required this.quantity,
    required this.unitPriceTl,
    required this.totalPriceTl,
  });

  String get formattedQuantity => formatQuantity(quantity);

  String get formattedUnitPriceTl => formatCustomerTl(unitPriceTl);
  String get formattedTotalPriceTl => formatCustomerTl(totalPriceTl);
}

class ServiceVisitCustomerPricing {
  final List<ServiceVisitCustomerItemPricing> items;
  final int materialTotalTl;
  final int laborAmountTl;
  final int vatTotalTl;
  final int subtotalTl;
  final int roundingDeltaTl;
  final int grandTotalTl;

  /// TP-021 (v2): indirim öncesi malzeme ara toplamı ve indirim tutarları.
  final int materialSubtotalTl;
  final int materialDiscountTl;
  final int laborBaseTl;
  final int laborDiscountTl;

  const ServiceVisitCustomerPricing({
    required this.items,
    required this.materialTotalTl,
    required this.laborAmountTl,
    required this.vatTotalTl,
    required this.subtotalTl,
    required this.roundingDeltaTl,
    required this.grandTotalTl,
    this.materialSubtotalTl = 0,
    this.materialDiscountTl = 0,
    this.laborBaseTl = 0,
    this.laborDiscountTl = 0,
  });

  bool get hasRoundingAdjustment => roundingDeltaTl != 0;
  bool get hasDiscount => materialDiscountTl > 0 || laborDiscountTl > 0;

  /// Kayıtlı v2 servis: sunucunun kesinleştirdiği tutarlar aynen kullanılır.
  factory ServiceVisitCustomerPricing.fromStoredV2(ServiceVisit visit) {
    final items = [
      for (final item in visit.items)
        ServiceVisitCustomerItemPricing(
          productCode: Product.cleanCode(item.productCode),
          materialName: () {
            final name = Product.cleanMaterialName(
              item.materialName,
              item.productCode,
            );
            return name.isEmpty ? '-' : name;
          }(),
          quantity: item.quantity,
          unitPriceTl: item.unitPrice.round(),
          totalPriceTl: item.totalPrice.round(),
        ),
    ];
    final material = visit.materialTotal.round();
    final labor = visit.laborAmount.round();
    final vat = visit.vatTotal.round();
    final subtotal = material + labor + vat;
    final grand = visit.grandTotal.round();
    return ServiceVisitCustomerPricing(
      items: List.unmodifiable(items),
      materialTotalTl: material,
      laborAmountTl: labor,
      vatTotalTl: vat,
      subtotalTl: subtotal,
      roundingDeltaTl: grand - subtotal,
      grandTotalTl: grand,
      materialSubtotalTl: visit.materialSubtotalTry.round(),
      materialDiscountTl: visit.materialDiscountTry.round(),
      laborBaseTl: labor + visit.laborDiscountTry.round(),
      laborDiscountTl: visit.laborDiscountTry.round(),
    );
  }

  String get formattedMaterialTotalTl => formatCustomerTl(materialTotalTl);
  String get formattedLaborAmountTl => formatCustomerTl(laborAmountTl);
  String get formattedVatTotalTl => formatCustomerTl(vatTotalTl);
  String get formattedSubtotalTl => formatCustomerTl(subtotalTl);
  String get formattedRoundingDeltaTl =>
      formatSignedCustomerTl(roundingDeltaTl);
  String get formattedGrandTotalTl => formatCustomerTl(grandTotalTl);

  factory ServiceVisitCustomerPricing.fromVisit(ServiceVisit visit) {
    if (visit.isV2) return ServiceVisitCustomerPricing.fromStoredV2(visit);
    final rate = visit.exchangeRate ?? 0;
    final rawMaterialTry = visit.materialTotal > 0
        ? visit.materialTotal
        : (rate > 0 ? visit.materialTotalUsd * rate : 0.0);
    final rawLaborTry = visit.laborAmount > 0
        ? visit.laborAmount
        : (rate > 0 ? visit.laborAmountUsd * rate : 0.0);
    final rawVatTry = visit.vatTotal > 0
        ? visit.vatTotal
        : (rate > 0 ? visit.vatTotalUsd * rate : 0.0);
    final rawGrandTry = visit.grandTotal > 0
        ? visit.grandTotal
        : (rate > 0
              ? visit.grandTotalUsd * rate
              : (rawMaterialTry + rawLaborTry + rawVatTry));

    final computed = ServiceVisitCustomerPricing.fromComponents(
      items: visit.items,
      exchangeRate: rate,
      vatRate: visit.vatRate,
      rawMaterialTry: rawMaterialTry,
      rawLaborTry: rawLaborTry,
      rawVatTry: rawVatTry,
      rawGrandTry: rawGrandTry,
    );

    // TP-019D: backend grand_total artık 50 TL'ye yuvarlanmış final servis
    // bedelidir (tek gerçek; cari de bunu kullanır). Kayıtlı servislerde o
    // sayı esas alınır. 50'nin katı olmayan değer eski ham kayıttır; onda
    // yerel hesap kullanılır (migration 0014 bunları da final'e çeker).
    final stored = visit.grandTotal;
    if (stored > 0 && stored == stored.roundToDouble() && stored % 50 == 0) {
      final finalTl = stored.round();
      return ServiceVisitCustomerPricing(
        items: computed.items,
        materialTotalTl: computed.materialTotalTl,
        laborAmountTl: computed.laborAmountTl,
        vatTotalTl: computed.vatTotalTl,
        subtotalTl: computed.subtotalTl,
        roundingDeltaTl: finalTl - computed.subtotalTl,
        grandTotalTl: finalTl,
      );
    }
    return computed;
  }

  factory ServiceVisitCustomerPricing.fromComponents({
    required List<ServiceVisitItem> items,
    required double exchangeRate,
    double vatRate = 0,
    required double rawMaterialTry,
    required double rawLaborTry,
    required double rawVatTry,
    required double rawGrandTry,
  }) {
    final customerItems = <ServiceVisitCustomerItemPricing>[];

    for (final item in items) {
      final rawUnitTry = item.unitPrice > 0
          ? item.unitPrice
          : (exchangeRate > 0 ? item.unitPriceUsd * exchangeRate : 0.0);
      final unitTl = rawUnitTry.round();
      final totalTl = (item.quantity * unitTl).round();
      final name = Product.cleanMaterialName(
        item.materialName,
        item.productCode,
      );
      customerItems.add(
        ServiceVisitCustomerItemPricing(
          productCode: Product.cleanCode(item.productCode),
          // Eski kayıtlarda dahili SKU/hash müşteri tarafına sızmaz.
          materialName: name.isEmpty ? '-' : name,
          quantity: item.quantity,
          unitPriceTl: unitTl,
          totalPriceTl: totalTl,
        ),
      );
    }

    final materialTl = customerItems.isNotEmpty
        ? customerItems.fold<int>(0, (sum, item) => sum + item.totalPriceTl)
        : rawMaterialTry.round();
    final laborTl = rawLaborTry.round();
    final baseBeforeVatTl = materialTl + laborTl;
    final vatTl = (vatRate > 0 && baseBeforeVatTl > 0)
        ? ((baseBeforeVatTl * vatRate) / 100.0).round()
        : rawVatTry.round();

    final computedSubtotalTl = materialTl + laborTl + vatTl;
    final subtotalTl = computedSubtotalTl > 0
        ? computedSubtotalTl
        : rawGrandTry.round();
    final grandTotalTl = roundToNearest50TL(subtotalTl);
    final roundingDeltaTl = grandTotalTl - subtotalTl;

    return ServiceVisitCustomerPricing(
      items: List.unmodifiable(customerItems),
      materialTotalTl: materialTl,
      laborAmountTl: laborTl,
      vatTotalTl: vatTl,
      subtotalTl: subtotalTl,
      roundingDeltaTl: roundingDeltaTl,
      grandTotalTl: grandTotalTl,
    );
  }
}

/// TP-021 sade servis formu hesabı; backend `price_service_v2` ile birebir.
///
/// 1. Satır TL = tam(miktar × tam(birim net TL)).
/// 2. Malzeme indirimi % ara toplama bir kez; servis indirimi % yalnız işçiliğe.
/// 3. KDV = tam((malzeme + işçilik) × oran); 4. ödenecek = en yakın 50 TL.
class ServicePricingV2 {
  final List<int> lineUnitsTl;
  final List<int> lineTotalsTl;
  final int materialSubtotalTl;
  final int materialDiscountTl;
  final int materialTl;
  final int laborBaseTl;
  final int laborDiscountTl;
  final int laborTl;
  final int vatTl;
  final int subtotalTl;
  final int grandTotalTl;

  const ServicePricingV2({
    required this.lineUnitsTl,
    required this.lineTotalsTl,
    required this.materialSubtotalTl,
    required this.materialDiscountTl,
    required this.materialTl,
    required this.laborBaseTl,
    required this.laborDiscountTl,
    required this.laborTl,
    required this.vatTl,
    required this.subtotalTl,
    required this.grandTotalTl,
  });

  /// [lines]: (miktar, birim net TL). Oranlar 0–100 aralığına sıkıştırılır.
  factory ServicePricingV2.compute({
    required List<(double, double)> lines,
    required double laborBaseTry,
    required double serviceDiscountRate,
    required double materialDiscountRate,
    double vatRate = 20,
  }) {
    double clampRate(double v) => v.isNaN ? 0 : v.clamp(0, 100).toDouble();
    final units = <int>[];
    final totals = <int>[];
    for (final (quantity, unitTry) in lines) {
      final unit = _halfUp(unitTry);
      units.add(unit);
      totals.add(_halfUp(quantity * unit));
    }
    final materialSubtotal = totals.fold<int>(0, (a, b) => a + b);
    final materialDiscount = _halfUp(
      materialSubtotal * clampRate(materialDiscountRate) / 100,
    );
    final material = materialSubtotal - materialDiscount;
    final laborBase = _halfUp(laborBaseTry < 0 ? 0 : laborBaseTry);
    final laborDiscount = _halfUp(
      laborBase * clampRate(serviceDiscountRate) / 100,
    );
    final labor = laborBase - laborDiscount;
    final base = material + labor;
    final vat = base > 0 ? _halfUp(base * clampRate(vatRate) / 100) : 0;
    final subtotal = base + vat;
    return ServicePricingV2(
      lineUnitsTl: List.unmodifiable(units),
      lineTotalsTl: List.unmodifiable(totals),
      materialSubtotalTl: materialSubtotal,
      materialDiscountTl: materialDiscount,
      materialTl: material,
      laborBaseTl: laborBase,
      laborDiscountTl: laborDiscount,
      laborTl: labor,
      vatTl: vat,
      subtotalTl: subtotal,
      grandTotalTl: roundToNearest50TL(subtotal),
    );
  }

  /// Liste fiyatı → iskontolu net birim (kendi para biriminde). Backend
  /// `operations_service.money` gibi 4 ondalığa yarım yukarı yuvarlanır; TL
  /// hesabı bu saklanan değerle yapılır.
  static double unitNet(double listPrice, double discountRate) =>
      _halfUp(listPrice * (100 - discountRate) / 100 * 10000) / 10000;

  /// Python ROUND_HALF_UP (sıfırdan uzağa) ile aynı; kayan nokta payı ile.
  static int _halfUp(double value) {
    if (value < 0) return -_halfUp(-value);
    return (value + 0.5 + 1e-9).floor();
  }
}

class ServiceVisitInternalPricing {
  final double sourceUsd;
  final double? exchangeRate;
  final DateTime? exchangeRateDate;
  final String? exchangeRateSource;
  final double rawGrandTotalTry;
  final int customerGrandTotalTl;

  const ServiceVisitInternalPricing({
    required this.sourceUsd,
    required this.exchangeRate,
    required this.exchangeRateDate,
    required this.exchangeRateSource,
    required this.rawGrandTotalTry,
    required this.customerGrandTotalTl,
  });

  String get formattedSourceUsd =>
      'Kaynak: ${_internalDecimalFormat.format(sourceUsd)} USD';

  String get formattedExchangeRate => exchangeRate != null && exchangeRate! > 0
      ? 'Kur: ${_internalDecimalFormat.format(exchangeRate!)}'
      : 'Kur: -';

  String get formattedCustomerTl =>
      'Müşteri: ${formatCustomerTl(customerGrandTotalTl)}';

  String get compactSummary =>
      '$formattedSourceUsd  •  $formattedExchangeRate  •  $formattedCustomerTl';
}

class ServiceVisitItem {
  final int? id;
  final String? productCode;
  final String materialName;
  final double quantity;
  final double unitPriceUsd;
  final double unitPrice;
  final double totalPriceUsd;
  final double totalPrice;

  /// TP-021 (v2) snapshot: katalog fiyatı, para birimi, iskonto ve kur.
  final int? productId;
  final String priceCurrency;
  final double? unitListPrice;
  final double discountRate;
  final double? unitNetPrice;
  final double? exchangeRateUsed;

  /// Birim (adet, metre, takım…); katalog dışı kalemde girilir.
  final String? unit;

  const ServiceVisitItem({
    this.id,
    this.productCode,
    required this.materialName,
    required this.quantity,
    required this.unitPriceUsd,
    required this.unitPrice,
    required this.totalPriceUsd,
    required this.totalPrice,
    this.productId,
    this.priceCurrency = 'USD',
    this.unitListPrice,
    this.discountRate = 0,
    this.unitNetPrice,
    this.exchangeRateUsed,
    this.unit,
  });

  /// v2 kayıt gövdesi: kaydedilmiş snapshot aynen geri gönderilir; sonradan
  /// değişen katalog fiyatı eski servise yansımaz.
  Map<String, dynamic> toV2Json() => {
    if (productId != null) 'product_id': productId,
    if (productCode != null && productCode!.isNotEmpty)
      'product_code': productCode,
    'material_name': materialName,
    'quantity': quantity,
    'price_currency': priceCurrency,
    'unit_list_price': unitListPrice ?? 0,
    'discount_rate': discountRate,
    if ((unit ?? '').isNotEmpty) 'unit': unit,
  };

  factory ServiceVisitItem.fromJson(
    Map<String, dynamic> json,
  ) => ServiceVisitItem(
    id: json['id'],
    productCode: json['product_code'],
    materialName: json['material_name'],
    quantity: (json['quantity'] as num).toDouble(),
    unitPriceUsd:
        ((json['unit_price_usd'] as num?) ?? (json['unit_price'] as num?) ?? 0)
            .toDouble(),
    unitPrice:
        ((json['unit_price'] as num?) ?? (json['unit_price_try'] as num?) ?? 0)
            .toDouble(),
    totalPriceUsd:
        ((json['total_price_usd'] as num?) ??
                (json['total_price'] as num?) ??
                0)
            .toDouble(),
    totalPrice:
        ((json['total_price'] as num?) ??
                (json['total_price_try'] as num?) ??
                0)
            .toDouble(),
    productId: json['product_id'] as int?,
    priceCurrency: (json['price_currency'] ?? 'USD') as String,
    unitListPrice: (json['unit_list_price'] as num?)?.toDouble(),
    discountRate: ((json['discount_rate'] as num?) ?? 0).toDouble(),
    unitNetPrice: (json['unit_net_price'] as num?)?.toDouble(),
    exchangeRateUsed: (json['exchange_rate_used'] as num?)?.toDouble(),
    unit: json['unit'] as String?,
  );

  Map<String, dynamic> toJson() => {
    if (productCode != null && productCode!.isNotEmpty)
      'product_code': productCode,
    'material_name': materialName,
    'quantity': quantity,
    'unit_price_usd': unitPriceUsd,
  };
}

class ServiceVisit {
  final int id;
  final int customerId;
  final int? serviceRequestId;
  final String? serviceCode;
  final DateTime scheduledDate;
  final DateTime? actualDate;
  final int? durationMinutes;
  final String status;
  final String chargeType;
  final String? customerCompanyName;
  final String? customerContactName;
  final String? customerPhone;
  final String? customerAddress;
  final String? complaint;
  final String? technicianName;
  final double laborAmountUsd;
  final double laborAmount;
  final double vatRate;
  final double materialTotalUsd;
  final double materialTotal;
  final double vatTotalUsd;
  final double vatTotal;
  final double grandTotalUsd;
  final double grandTotal;
  final double? exchangeRate;
  final DateTime? exchangeRateDate;
  final String? exchangeRateSource;
  final String baseCurrency;
  final String displayCurrency;
  final String? notes;
  final String? technicianNotes;
  final DateTime createdAt;
  final List<ServiceVisitItem> items;

  /// TP-021: 1 = eski USD formu, 2 = sade mobil form (TL işçilik, % indirim).
  final int pricingVersion;
  final double laborAmountTry;
  final double? standardFeeTry;
  final double serviceDiscountRate;
  final double materialDiscountRate;
  final double materialSubtotalTry;
  final double materialDiscountTry;
  final double laborDiscountTry;
  final double? eurExchangeRate;
  final DateTime? eurExchangeRateDate;
  final int? technicianUserId;

  /// Servis sonucu (her servis kapanır); eski kayıtlarda boş.
  final String? serviceResult;
  final String? resultNote;

  bool get isV2 => pricingVersion >= 2;

  const ServiceVisit({
    required this.id,
    required this.customerId,
    this.serviceRequestId,
    this.serviceCode,
    required this.scheduledDate,
    this.actualDate,
    this.durationMinutes,
    required this.status,
    this.chargeType = 'paid',
    this.customerCompanyName,
    this.customerContactName,
    this.customerPhone,
    this.customerAddress,
    this.complaint,
    this.technicianName,
    required this.laborAmountUsd,
    required this.laborAmount,
    required this.vatRate,
    required this.materialTotalUsd,
    required this.materialTotal,
    required this.vatTotalUsd,
    required this.vatTotal,
    required this.grandTotalUsd,
    required this.grandTotal,
    this.exchangeRate,
    this.exchangeRateDate,
    this.exchangeRateSource,
    this.baseCurrency = 'USD',
    this.displayCurrency = 'TRY',
    this.notes,
    this.technicianNotes,
    required this.createdAt,
    required this.items,
    this.pricingVersion = 1,
    this.laborAmountTry = 0,
    this.standardFeeTry,
    this.serviceDiscountRate = 0,
    this.materialDiscountRate = 0,
    this.materialSubtotalTry = 0,
    this.materialDiscountTry = 0,
    this.laborDiscountTry = 0,
    this.eurExchangeRate,
    this.eurExchangeRateDate,
    this.technicianUserId,
    this.serviceResult,
    this.resultNote,
  });

  factory ServiceVisit.fromJson(Map<String, dynamic> json) => ServiceVisit(
    id: json['id'],
    customerId: json['customer_id'],
    serviceRequestId: json['service_request_id'],
    serviceCode: json['service_code'],
    scheduledDate: DateTime.parse(json['scheduled_date']),
    actualDate: json['actual_date'] != null
        ? DateTime.parse(json['actual_date'])
        : null,
    durationMinutes: json['duration_minutes'],
    status: json['status'],
    chargeType: (json['charge_type'] ?? 'paid') as String,
    customerCompanyName: json['customer_company_name'],
    customerContactName: json['customer_contact_name'],
    customerPhone: json['customer_phone'],
    customerAddress: json['customer_address'],
    complaint: json['complaint'],
    technicianName: json['technician_name'],
    laborAmountUsd:
        ((json['labor_amount_usd'] as num?) ??
                (json['labor_amount'] as num?) ??
                0)
            .toDouble(),
    laborAmount:
        ((json['labor_amount'] as num?) ??
                (json['labor_amount_try'] as num?) ??
                0)
            .toDouble(),
    vatRate: ((json['vat_rate'] as num?) ?? 20).toDouble(),
    materialTotalUsd:
        ((json['material_total_usd'] as num?) ??
                (json['material_total'] as num?) ??
                0)
            .toDouble(),
    materialTotal:
        ((json['material_total'] as num?) ??
                (json['material_total_try'] as num?) ??
                0)
            .toDouble(),
    vatTotalUsd:
        ((json['vat_total_usd'] as num?) ?? (json['vat_total'] as num?) ?? 0)
            .toDouble(),
    vatTotal: ((json['vat_total'] as num?) ?? 0).toDouble(),
    grandTotalUsd:
        ((json['grand_total_usd'] as num?) ??
                (json['grand_total'] as num?) ??
                0)
            .toDouble(),
    grandTotal:
        ((json['grand_total'] as num?) ??
                (json['grand_total_try'] as num?) ??
                0)
            .toDouble(),
    exchangeRate: (json['exchange_rate'] as num?)?.toDouble(),
    exchangeRateDate: json['exchange_rate_date'] != null
        ? DateTime.parse(json['exchange_rate_date'])
        : null,
    exchangeRateSource: json['exchange_rate_source'] as String?,
    baseCurrency: (json['base_currency'] ?? 'USD') as String,
    displayCurrency: (json['display_currency'] ?? 'TRY') as String,
    notes: json['notes'],
    technicianNotes: json['technician_notes'],
    createdAt: DateTime.parse(json['created_at']),
    items: (json['items'] as List? ?? [])
        .map((e) => ServiceVisitItem.fromJson(e))
        .toList(),
    pricingVersion: (json['pricing_version'] as int?) ?? 1,
    laborAmountTry: ((json['labor_amount_try'] as num?) ?? 0).toDouble(),
    standardFeeTry: (json['standard_fee_try'] as num?)?.toDouble(),
    serviceDiscountRate: ((json['service_discount_rate'] as num?) ?? 0)
        .toDouble(),
    materialDiscountRate: ((json['material_discount_rate'] as num?) ?? 0)
        .toDouble(),
    materialSubtotalTry: ((json['material_subtotal_try'] as num?) ?? 0)
        .toDouble(),
    materialDiscountTry: ((json['material_discount_try'] as num?) ?? 0)
        .toDouble(),
    laborDiscountTry: ((json['labor_discount_try'] as num?) ?? 0).toDouble(),
    eurExchangeRate: (json['eur_exchange_rate'] as num?)?.toDouble(),
    eurExchangeRateDate: json['eur_exchange_rate_date'] != null
        ? DateTime.parse(json['eur_exchange_rate_date'])
        : null,
    technicianUserId: json['technician_user_id'] as int?,
    serviceResult: json['service_result'] as String?,
    resultNote: json['result_note'] as String?,
  );

  /// Karar kaydı 2026-10-06: servis sonucu seçenekleri (sıra ekrandaki sıra).
  static const Map<String, String> serviceResultLabels = {
    'done': 'İşlem tamamlandı',
    'parts_needed': 'Parça gerekli',
    'customer_absent': 'Müşteri yerinde yoktu',
    'customer_declined': 'Müşteri işlemi istemedi',
    'no_action': 'Sorun tespit edildi / işlem yapılmadı',
    'revisit_needed': 'Tekrar ziyaret gerekli',
    'other': 'Diğer',
  };

  /// Bu sonuçlarda formdan yeni (takip) servis talebi açılabilir.
  static const followUpResults = {'parts_needed', 'revisit_needed'};

  String? get serviceResultLabel => serviceResult == null
      ? null
      : serviceResultLabels[serviceResult] ?? serviceResult;

  static const Map<String, String> statusLabels = {
    'scheduled': 'Planlandı',
    'in_progress': 'Devam Ediyor',
    'completed': 'Tamamlandı',
    'cancelled': 'İptal',
  };

  String get statusLabel => statusLabels[status] ?? status;
  static const chargeTypeLabels = {
    'paid': 'Ücretli',
    'free': 'Ücretsiz',
    'warranty': 'Garanti',
    'maintenance': 'Bakım',
    'contract': 'Sözleşme',
  };
  String get chargeTypeLabel => chargeTypeLabels[chargeType] ?? chargeType;
  bool get hasExchangeRate => exchangeRate != null && exchangeRate! > 0;

  ServiceVisitCustomerPricing get customerPricing =>
      ServiceVisitCustomerPricing.fromVisit(this);

  /// v1: yalnız "Ücretli" servis tahsil edilir (garanti/ücretsiz/bakım/
  /// sözleşme → 0 TL). v2 (TP-021): ücretsiz serviste işçilik 0'dır ama
  /// malzeme bedeli tahsil edilir; cari de kesinleşmiş final TL'yi yazar.
  bool get isChargeable => isV2 ? grandTotal > 0 : chargeType == 'paid';

  /// Müşteri belgesinde ve caride görünen tek servis bedeli (TL, final).
  int get payableTotalTl => isChargeable ? customerPricing.grandTotalTl : 0;

  String get formattedPayableTotalTl => formatCustomerTl(payableTotalTl);

  ServiceVisitInternalPricing get internalPricing {
    final pricing = customerPricing;
    final rate = exchangeRate ?? 0;
    final rawTry = grandTotal > 0
        ? grandTotal
        : (rate > 0 ? grandTotalUsd * rate : 0.0);
    return ServiceVisitInternalPricing(
      sourceUsd: grandTotalUsd,
      exchangeRate: exchangeRate,
      exchangeRateDate: exchangeRateDate,
      exchangeRateSource: exchangeRateSource,
      rawGrandTotalTry: rawTry,
      customerGrandTotalTl: pricing.grandTotalTl,
    );
  }
}
