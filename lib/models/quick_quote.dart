import 'product.dart';

class QuickQuoteTemplate {
  final String id;
  final String name;
  final String category;
  final bool supportsPoe;
  final bool supportsStorage;

  const QuickQuoteTemplate({
    required this.id,
    required this.name,
    required this.category,
    required this.supportsPoe,
    required this.supportsStorage,
  });

  factory QuickQuoteTemplate.fromJson(Map<String, dynamic> json) =>
      QuickQuoteTemplate(
        id: json['template_id'] as String,
        name: json['display_name'] as String,
        category: json['category'] as String,
        supportsPoe: json['supports_poe'] as bool,
        supportsStorage: json['supports_storage'] as bool,
      );
}

class QuickQuoteLine {
  final String key;
  final String label;
  final double quantity;
  final String unit;
  final List<Product> candidates;
  final int? recommendedProductId;

  const QuickQuoteLine({
    required this.key,
    required this.label,
    required this.quantity,
    required this.unit,
    required this.candidates,
    this.recommendedProductId,
  });

  factory QuickQuoteLine.fromJson(Map<String, dynamic> json) => QuickQuoteLine(
    key: json['key'] as String,
    label: json['label'] as String,
    quantity: (json['quantity'] as num).toDouble(),
    unit: json['unit'] as String,
    candidates: (json['candidates'] as List)
        .map((p) => Product.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList(),
    recommendedProductId: json['recommended_product_id'] as int?,
  );
}

class QuickQuotePreview {
  final String title;
  final Map<String, dynamic> summary;
  final List<String> warnings;
  final List<QuickQuoteLine> lines;

  const QuickQuotePreview({
    required this.title,
    required this.summary,
    required this.warnings,
    required this.lines,
  });

  factory QuickQuotePreview.fromJson(Map<String, dynamic> json) =>
      QuickQuotePreview(
        title: json['title'] as String,
        summary: Map<String, dynamic>.from(json['summary'] as Map),
        warnings: List<String>.from(json['warnings'] as List),
        lines: (json['lines'] as List)
            .map(
              (line) => QuickQuoteLine.fromJson(
                Map<String, dynamic>.from(line as Map),
              ),
            )
            .toList(),
      );
}

/// The wizard only creates draft rows. Saving the quote creates the snapshot.
class QuickQuoteDraftItem {
  final Product? product;
  final String? productCode;
  final String priceCurrency;
  final double? sourceListPrice;
  final double? sourceUnitPrice;
  final double? listPriceUsd;
  final double discountRate;
  final String description;
  final double quantity;
  final String unit;
  final double unitPriceUsd;
  final double vatRate;

  const QuickQuoteDraftItem({
    this.product,
    this.productCode,
    this.priceCurrency = 'USD',
    this.sourceListPrice,
    this.sourceUnitPrice,
    this.listPriceUsd,
    this.discountRate = 0,
    required this.description,
    required this.quantity,
    required this.unit,
    required this.unitPriceUsd,
    required this.vatRate,
  });
}

class QuickQuoteDraft {
  final String title;
  final List<QuickQuoteDraftItem> items;
  final String? customerNote;

  const QuickQuoteDraft({
    required this.title,
    required this.items,
    this.customerNote,
  });
}
