import 'package:intl/intl.dart';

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

  String get formattedQuantity {
    if (quantity == quantity.roundToDouble()) {
      return quantity.round().toString();
    }
    return _internalDecimalFormat.format(quantity);
  }

  String get formattedUnitPriceTl => formatCustomerTl(unitPriceTl);
  String get formattedTotalPriceTl => formatCustomerTl(totalPriceTl);
}

class ServiceVisitCustomerPricing {
  final List<ServiceVisitCustomerItemPricing> items;
  final int materialTotalTl;
  final int laborAmountTl;
  final int vatTotalTl;
  final int grandTotalTl;

  const ServiceVisitCustomerPricing({
    required this.items,
    required this.materialTotalTl,
    required this.laborAmountTl,
    required this.vatTotalTl,
    required this.grandTotalTl,
  });

  String get formattedMaterialTotalTl => formatCustomerTl(materialTotalTl);
  String get formattedLaborAmountTl => formatCustomerTl(laborAmountTl);
  String get formattedVatTotalTl => formatCustomerTl(vatTotalTl);
  String get formattedGrandTotalTl => formatCustomerTl(grandTotalTl);

  factory ServiceVisitCustomerPricing.fromVisit(ServiceVisit visit) {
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

    return ServiceVisitCustomerPricing.fromComponents(
      items: visit.items,
      exchangeRate: rate,
      rawMaterialTry: rawMaterialTry,
      rawLaborTry: rawLaborTry,
      rawVatTry: rawVatTry,
      rawGrandTry: rawGrandTry,
    );
  }

  factory ServiceVisitCustomerPricing.fromComponents({
    required List<ServiceVisitItem> items,
    required double exchangeRate,
    required double rawMaterialTry,
    required double rawLaborTry,
    required double rawVatTry,
    required double rawGrandTry,
  }) {
    final grandTotalTl = roundToNearest50TL(rawGrandTry);
    final customerItems = <ServiceVisitCustomerItemPricing>[];

    for (final item in items) {
      final rawUnitTry = item.unitPrice > 0
          ? item.unitPrice
          : (exchangeRate > 0 ? item.unitPriceUsd * exchangeRate : 0.0);
      final rawTotalTry = item.totalPrice > 0
          ? item.totalPrice
          : (exchangeRate > 0
                ? item.totalPriceUsd * exchangeRate
                : rawUnitTry * item.quantity);
      final unitTl = rawUnitTry.round();
      final totalTl = item.quantity == item.quantity.roundToDouble()
          ? (unitTl * item.quantity.round())
          : rawTotalTry.round();
      customerItems.add(
        ServiceVisitCustomerItemPricing(
          productCode: item.productCode,
          materialName: item.materialName,
          quantity: item.quantity,
          unitPriceTl: unitTl,
          totalPriceTl: totalTl,
        ),
      );
    }

    var materialTl = customerItems.isNotEmpty
        ? customerItems.fold<int>(0, (sum, item) => sum + item.totalPriceTl)
        : rawMaterialTry.round();
    var laborTl = rawLaborTry.round();
    var vatTl = rawVatTry.round();

    final delta = grandTotalTl - (materialTl + laborTl + vatTl);
    if (delta != 0) {
      if (laborTl > 0 && laborTl + delta >= 0) {
        laborTl += delta;
      } else if (vatTl > 0 && vatTl + delta >= 0) {
        vatTl += delta;
      } else if (customerItems.isNotEmpty) {
        final lastIndex = customerItems.length - 1;
        final last = customerItems[lastIndex];
        final adjustedTotalTl = (last.totalPriceTl + delta).clamp(
          0,
          1 << 30,
        );
        final isWholeQty =
            last.quantity > 0 && last.quantity == last.quantity.roundToDouble();
        final qtyInt = isWholeQty ? last.quantity.round() : 1;
        final adjustedUnitTl = isWholeQty && adjustedTotalTl % qtyInt == 0
            ? adjustedTotalTl ~/ qtyInt
            : last.unitPriceTl;
        customerItems[lastIndex] = ServiceVisitCustomerItemPricing(
          productCode: last.productCode,
          materialName: last.materialName,
          quantity: last.quantity,
          unitPriceTl: adjustedUnitTl,
          totalPriceTl: adjustedTotalTl,
        );
        materialTl = customerItems.fold<int>(
          0,
          (sum, item) => sum + item.totalPriceTl,
        );
      } else {
        materialTl = (materialTl + delta).clamp(0, 1 << 30);
      }
    }

    return ServiceVisitCustomerPricing(
      items: List.unmodifiable(customerItems),
      materialTotalTl: materialTl,
      laborAmountTl: laborTl,
      vatTotalTl: vatTl,
      grandTotalTl: grandTotalTl,
    );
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

  const ServiceVisitItem({
    this.id,
    this.productCode,
    required this.materialName,
    required this.quantity,
    required this.unitPriceUsd,
    required this.unitPrice,
    required this.totalPriceUsd,
    required this.totalPrice,
  });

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
  );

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
