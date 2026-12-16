/// Kaydedilmiş teklif snapshot değeri doluysa onu döndürür; yalnız snapshot
/// boşsa (legacy teklif) canlı müşteri kartındaki değere düşer.
String? preferSnapshotText(String? snapshot, String? live) {
  if (snapshot != null && snapshot.trim().isNotEmpty) return snapshot;
  if (live != null && live.trim().isNotEmpty) return live;
  return null;
}

class QuoteItem {
  final int? id;
  final String? productCode;
  final String description;
  final double quantity;
  final String unit;
  final double unitPriceUsd;
  final double? listPriceUsd;
  final String priceCurrency;
  final double? sourceListPrice;
  final double? sourceUnitPrice;
  final double? sourceTotalPrice;
  final double discountRate;
  final double unitPrice;
  final double vatRate;
  final double totalPriceUsd;
  final double totalPrice;
  final bool showImage;

  const QuoteItem({
    this.id,
    this.productCode,
    required this.description,
    required this.quantity,
    required this.unit,
    required this.unitPriceUsd,
    this.listPriceUsd,
    this.priceCurrency = 'USD',
    this.sourceListPrice,
    this.sourceUnitPrice,
    this.sourceTotalPrice,
    this.discountRate = 0,
    required this.unitPrice,
    required this.vatRate,
    required this.totalPriceUsd,
    required this.totalPrice,
    this.showImage = true,
  });

  double get nativeUnitPrice => sourceUnitPrice ?? unitPriceUsd;
  double get nativeListPrice =>
      sourceListPrice ?? listPriceUsd ?? nativeUnitPrice;
  double get nativeTotalPrice => sourceTotalPrice ?? totalPriceUsd;
  double get nativeSubtotal => quantity * nativeUnitPrice;
  double get subtotal => quantity * unitPrice;
  double get subtotalUsd => quantity * unitPriceUsd;
  double get vatAmount => totalPrice - subtotal;
  double get vatAmountUsd => totalPriceUsd - subtotalUsd;

  /// Müşteriye gösterilen satır tutarı her zaman KDV hariçtir
  /// (Miktar × Birim Fiyat). KDV yalnız toplamlar bloğunda, bir kez eklenir.
  /// [totalPrice] (backend'in KDV dahil satır tutarı) yalnız hesap için kalır.
  double get netLineTotal => subtotal;
  double get nativeNetLineTotal => nativeSubtotal;

  factory QuoteItem.fromJson(Map<String, dynamic> json) => QuoteItem(
    id: json['id'],
    productCode: json['product_code'],
    priceCurrency: json['price_currency'] as String? ?? 'USD',
    sourceListPrice: (json['source_list_price'] as num?)?.toDouble(),
    sourceUnitPrice: (json['source_unit_price'] as num?)?.toDouble(),
    sourceTotalPrice: (json['source_total_price'] as num?)?.toDouble(),
    listPriceUsd: (json['list_price_usd'] as num?)?.toDouble(),
    discountRate: (json['discount_rate'] as num?)?.toDouble() ?? 0,
    description: json['description'],
    quantity: (json['quantity'] as num).toDouble(),
    unit: (json['unit'] ?? 'Adet') as String,
    unitPriceUsd:
        ((json['unit_price_usd'] as num?) ?? (json['unit_price'] as num?) ?? 0)
            .toDouble(),
    unitPrice:
        ((json['unit_price'] as num?) ?? (json['unit_price_try'] as num?) ?? 0)
            .toDouble(),
    vatRate: ((json['vat_rate'] as num?) ?? 20).toDouble(),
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
    showImage: (json['show_image'] as bool?) ?? true,
  );

  Map<String, dynamic> toJson() => {
    if (productCode != null && productCode!.isNotEmpty)
      'product_code': productCode,
    'description': description,
    'quantity': quantity,
    'unit': unit,
    'unit_price_usd': unitPriceUsd,
    'price_currency': priceCurrency,
    if (sourceListPrice != null) 'source_list_price': sourceListPrice,
    if (sourceUnitPrice != null) 'source_unit_price': sourceUnitPrice,
    if (listPriceUsd != null) 'list_price_usd': listPriceUsd,
    'discount_rate': discountRate,
    'vat_rate': vatRate,
    'show_image': showImage,
  };
}

class Quote {
  final int id;
  final int customerId;
  final int? serviceRequestId;
  final String? quoteCode;
  final int revisionNumber;
  final int? rootQuoteId;
  final bool isActive;
  final int? parentQuoteId;
  final String title;
  final String? description;
  final String? customerCompanyName;
  final String? customerContactName;
  final String? customerPhone;
  final String? customerAddress;
  final String? customerEmail;
  final String? customerTaxNumber;
  final String? customerTaxOffice;
  final double subtotalUsd;
  final double subtotal;
  final double vatTotalUsd;
  final double vatTotal;
  final double totalAmountUsd;
  final double totalAmount;
  final double? eurExchangeRate;
  final DateTime? eurExchangeRateDate;
  final String? eurExchangeRateSource;
  final double? exchangeRate;
  final DateTime? exchangeRateDate;
  final String? exchangeRateSource;
  final String baseCurrency;
  final String displayCurrency;
  final String status;
  final DateTime? issuedAt;
  final DateTime? validUntil;
  final String? deliveryTime;
  final String? paymentTerms;
  final String? termsAndConditions;
  final bool pricesIncludeVat;
  final bool showVat;
  final String? notes;
  final DateTime createdAt;
  final List<QuoteItem> items;
  final List<String> pricingWarnings;

  const Quote({
    required this.id,
    required this.customerId,
    this.serviceRequestId,
    this.quoteCode,
    this.revisionNumber = 0,
    this.rootQuoteId,
    this.isActive = true,
    this.parentQuoteId,
    required this.title,
    this.description,
    this.customerCompanyName,
    this.customerContactName,
    this.customerPhone,
    this.customerAddress,
    this.customerEmail,
    this.customerTaxNumber,
    this.customerTaxOffice,
    required this.subtotalUsd,
    required this.subtotal,
    required this.vatTotalUsd,
    required this.vatTotal,
    required this.totalAmountUsd,
    required this.totalAmount,
    this.eurExchangeRate,
    this.eurExchangeRateDate,
    this.eurExchangeRateSource,
    this.exchangeRate,
    this.exchangeRateDate,
    this.exchangeRateSource,
    this.baseCurrency = 'USD',
    this.displayCurrency = 'TRY',
    required this.status,
    this.issuedAt,
    this.validUntil,
    this.deliveryTime,
    this.paymentTerms,
    this.termsAndConditions,
    required this.pricesIncludeVat,
    this.showVat = true,
    this.notes,
    required this.createdAt,
    required this.items,
    this.pricingWarnings = const [],
  });

  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
    id: json['id'],
    customerId: json['customer_id'],
    serviceRequestId: json['service_request_id'],
    quoteCode: json['quote_code'],
    revisionNumber: (json['revision_number'] as num?)?.toInt() ?? 0,
    rootQuoteId: json['root_quote_id'] as int?,
    isActive: json['is_active'] != false,
    parentQuoteId: json['parent_quote_id'] as int?,
    title: json['title'],
    description: json['description'],
    customerCompanyName: json['customer_company_name'],
    customerContactName: json['customer_contact_name'],
    customerPhone: json['customer_phone'],
    customerAddress: json['customer_address'],
    customerEmail: json['customer_email'],
    customerTaxNumber: json['customer_tax_number'],
    customerTaxOffice: json['customer_tax_office'],
    subtotalUsd:
        ((json['subtotal_usd'] as num?) ??
                (json['subtotal'] as num?) ??
                (json['total_amount_usd'] as num?) ??
                0)
            .toDouble(),
    subtotal:
        ((json['subtotal'] as num?) ?? (json['total_amount'] as num?) ?? 0)
            .toDouble(),
    vatTotalUsd:
        ((json['vat_total_usd'] as num?) ?? (json['vat_total'] as num?) ?? 0)
            .toDouble(),
    vatTotal: ((json['vat_total'] as num?) ?? 0).toDouble(),
    totalAmountUsd:
        ((json['total_amount_usd'] as num?) ??
                (json['total_amount'] as num?) ??
                0)
            .toDouble(),
    totalAmount:
        ((json['total_amount'] as num?) ??
                (json['total_amount_try'] as num?) ??
                0)
            .toDouble(),
    eurExchangeRate: (json['eur_exchange_rate'] as num?)?.toDouble(),
    eurExchangeRateDate: DateTime.tryParse(
      json['eur_exchange_rate_date'] as String? ?? '',
    ),
    eurExchangeRateSource: json['eur_exchange_rate_source'] as String?,
    exchangeRate: (json['exchange_rate'] as num?)?.toDouble(),
    exchangeRateDate: json['exchange_rate_date'] != null
        ? DateTime.parse(json['exchange_rate_date'])
        : null,
    exchangeRateSource: json['exchange_rate_source'] as String?,
    baseCurrency: (json['base_currency'] ?? 'USD') as String,
    displayCurrency: (json['display_currency'] ?? 'TRY') as String,
    status: json['status'],
    issuedAt: json['issued_at'] != null
        ? DateTime.parse(json['issued_at'])
        : null,
    validUntil: json['valid_until'] != null
        ? DateTime.parse(json['valid_until'])
        : null,
    deliveryTime: json['delivery_time'],
    paymentTerms: json['payment_terms'],
    termsAndConditions: json['terms_and_conditions'],
    pricesIncludeVat: json['prices_include_vat'] ?? true,
    showVat: (json['show_vat'] as bool?) ?? true,
    notes: json['notes'],
    createdAt: DateTime.parse(json['created_at']),
    items: (json['items'] as List? ?? [])
        .map((e) => QuoteItem.fromJson(e))
        .toList(),
    pricingWarnings: switch (json['pricing_warnings']) {
      final List warnings => warnings
          .whereType<String>()
          .map((warning) => warning.trim())
          .where((warning) => warning.isNotEmpty)
          .toList(growable: false),
      _ => const [],
    },
  );

  static const Map<String, String> statusLabels = {
    'draft': 'Taslak',
    'sent': 'Gönderildi',
    'accepted': 'Kabul Edildi',
    'rejected': 'Reddedildi',
    'expired': 'Süresi Doldu',
  };

  bool get hasForeignCurrency => items.any((i) => i.priceCurrency != 'USD');
  Map<String, double> get nativeTotals => _nativeTotals(gross: true);

  /// Para birimi bazında KDV hariç kalem toplamları (belge ve ekranlarda
  /// gösterilen değer; satır tutarlarıyla aynı bazda).
  Map<String, double> get nativeNetTotals => _nativeTotals(gross: false);

  Map<String, double> _nativeTotals({required bool gross}) {
    final result = <String, double>{};
    for (final item in items) {
      final value = gross ? item.nativeTotalPrice : item.nativeNetLineTotal;
      result.update(
        item.priceCurrency,
        (current) => current + value,
        ifAbsent: () => value,
      );
    }
    return result;
  }

  /// Kullanıcıya görünen tek KDV kontrolü. Kayıtta `show_vat` alanıdır;
  /// `prices_include_vat` bununla aynı tutulur ve ayrıca gösterilmez.
  /// Açık: KDV hesaplanır ve genel toplama bir kez eklenir.
  /// Kapalı: fiyatlar KDV hariçtir, toplamlara KDV eklenmez.
  bool get vatIncluded => showVat;

  /// Müşteriye gösterilen genel toplam (TL): KDV açıksa brüt, kapalıysa net.
  double get customerTotal => vatIncluded ? totalAmount : subtotal;

  /// Müşteriye gösterilen genel toplamın USD karşılığı.
  double get customerTotalUsd => vatIncluded ? totalAmountUsd : subtotalUsd;

  String get statusLabel => statusLabels[status] ?? status;
  String get revisionLabel => 'R$revisionNumber';
  bool get hasExchangeRate => exchangeRate != null && exchangeRate! > 0;
}
