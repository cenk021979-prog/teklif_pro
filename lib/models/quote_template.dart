import 'product.dart';
import 'quick_quote.dart';
import 'quote.dart';

double _number(Object? value, [double fallback = 0]) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? fallback;

class QuoteTemplateRow {
  final String? productCode;
  final String description;
  final double quantity;
  final String unit;
  final String priceCurrency;
  final double? sourceListPrice;
  final double listPriceUsd;
  final double discountRate;
  final double vatRate;

  const QuoteTemplateRow({
    this.productCode,
    required this.description,
    required this.quantity,
    required this.unit,
    this.priceCurrency = 'USD',
    this.sourceListPrice,
    required this.listPriceUsd,
    required this.discountRate,
    required this.vatRate,
  });

  factory QuoteTemplateRow.fromJson(Map<String, dynamic> json) =>
      QuoteTemplateRow(
        productCode: json['product_code'] as String?,
        description: json['description'] as String,
        quantity: _number(json['quantity']),
        unit: json['unit'] as String,
        priceCurrency: json['price_currency'] as String? ?? 'USD',
        sourceListPrice: json['source_list_price'] == null
            ? null
            : _number(json['source_list_price']),
        listPriceUsd: _number(json['list_price_usd']),
        discountRate: _number(json['discount_rate']),
        vatRate: _number(json['vat_rate'], 20),
      );

  factory QuoteTemplateRow.fromQuoteItem(QuoteItem item) => QuoteTemplateRow(
    productCode: item.productCode,
    priceCurrency: item.priceCurrency,
    sourceListPrice: item.nativeListPrice,
    description: item.description,
    quantity: item.quantity,
    unit: item.unit,
    listPriceUsd:
        item.listPriceUsd ??
        (item.discountRate < 100
            ? item.unitPriceUsd / (1 - item.discountRate / 100)
            : item.unitPriceUsd),
    discountRate: item.discountRate,
    vatRate: item.vatRate,
  );

  Map<String, dynamic> toJson() => {
    'product_code': productCode,
    'description': description,
    'quantity': quantity,
    'unit': unit,
    'price_currency': priceCurrency,
    if (sourceListPrice != null)
      'source_list_price': double.parse(sourceListPrice!.toStringAsFixed(4)),
    'list_price_usd': double.parse(listPriceUsd.toStringAsFixed(4)),
    'discount_rate': discountRate,
    'vat_rate': vatRate,
  };
}

class SavedQuoteTemplate {
  final int id;
  final String title;
  final List<QuoteTemplateRow> rows;
  final DateTime updatedAt;

  const SavedQuoteTemplate({
    required this.id,
    required this.title,
    required this.rows,
    required this.updatedAt,
  });

  factory SavedQuoteTemplate.fromJson(Map<String, dynamic> json) =>
      SavedQuoteTemplate(
        id: json['id'] as int,
        title: json['title'] as String,
        rows: (json['rows'] as List)
            .map((row) => QuoteTemplateRow.fromJson(row))
            .toList(),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );
}

class SavedQuoteTemplatePreview {
  final QuickQuoteDraft draft;
  final List<String> warnings;
  final List<String> priceSources;

  const SavedQuoteTemplatePreview({
    required this.draft,
    required this.warnings,
    required this.priceSources,
  });

  factory SavedQuoteTemplatePreview.fromJson(Map<String, dynamic> json) {
    final rows = (json['rows'] as List).cast<Map<String, dynamic>>();
    return SavedQuoteTemplatePreview(
      draft: QuickQuoteDraft(
        title: json['title'] as String,
        items: rows
            .map(
              (row) => QuickQuoteDraftItem(
                product: row['product'] == null
                    ? null
                    : Product.fromJson(row['product']),
                productCode: row['product_code'] as String?,
                description: row['description'] as String,
                quantity: _number(row['quantity']),
                unit: row['unit'] as String,
                priceCurrency: row['price_currency'] as String? ?? 'USD',
                sourceListPrice: row['source_list_price'] == null
                    ? null
                    : _number(row['source_list_price']),
                sourceUnitPrice: row['source_unit_price'] == null
                    ? null
                    : _number(row['source_unit_price']),
                unitPriceUsd: _number(row['unit_price_usd']),
                listPriceUsd: _number(row['list_price_usd']),
                discountRate: _number(row['discount_rate']),
                vatRate: _number(row['vat_rate'], 20),
              ),
            )
            .toList(),
      ),
      warnings: List<String>.from(json['warnings'] as List),
      priceSources: rows.map((row) => row['price_source'] as String).toList(),
    );
  }
}
