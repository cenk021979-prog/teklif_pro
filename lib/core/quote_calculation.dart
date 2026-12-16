import '../models/quote.dart';

/// Draft preview only; the backend remains authoritative when saving a quote.
class QuoteCalculation {
  final List<QuoteItem> items;
  final double subtotalUsd;
  final double vatUsd;
  final double subtotalTry;
  final double vatTry;
  final double totalTry;

  const QuoteCalculation._(
    this.items,
    this.subtotalUsd,
    this.vatUsd,
    this.subtotalTry,
    this.vatTry,
    this.totalTry,
  );

  double get totalUsd => subtotalUsd + vatUsd;
  static double money(double value) => double.parse(value.toStringAsFixed(4));

  factory QuoteCalculation.calculate(
    List<QuoteItem> source, {
    required double usdTry,
    required double eurTry,
  }) {
    final items = <QuoteItem>[];
    final groups = <String, List<double>>{};
    var subtotalUsd = 0.0;
    var vatUsd = 0.0;
    for (final item in source) {
      final rate = switch (item.priceCurrency) {
        'EUR' => eurTry,
        'TRY' => 1.0,
        _ => usdTry,
      };
      final factor = item.priceCurrency == 'USD'
          ? 1.0
          : (usdTry > 0 ? rate / usdTry : 0.0);
      final unit = money(item.nativeListPrice * (1 - item.discountRate / 100));
      final sub = money(item.quantity * unit);
      final vat = money(sub * item.vatRate / 100);
      final group = groups.putIfAbsent(item.priceCurrency, () => [0, 0, rate]);
      group[0] += sub;
      group[1] += vat;
      subtotalUsd += money(sub * factor);
      vatUsd += money(vat * factor);
      items.add(
        QuoteItem(
          productCode: item.productCode,
          description: item.description,
          quantity: item.quantity,
          unit: item.unit,
          priceCurrency: item.priceCurrency,
          sourceListPrice: item.nativeListPrice,
          sourceUnitPrice: unit,
          sourceTotalPrice: sub + vat,
          discountRate: item.discountRate,
          listPriceUsd: money(item.nativeListPrice * factor),
          unitPriceUsd: money(unit * factor),
          unitPrice: money(unit * rate),
          vatRate: item.vatRate,
          totalPriceUsd: money(sub * factor) + money(vat * factor),
          totalPrice: money((sub + vat) * rate),
          showImage: item.showImage,
        ),
      );
    }
    return QuoteCalculation._(
      items,
      subtotalUsd,
      vatUsd,
      groups.values.fold(0, (sum, g) => sum + money(g[0] * g[2])),
      groups.values.fold(0, (sum, g) => sum + money(g[1] * g[2])),
      groups.values.fold(0, (sum, g) => sum + money((g[0] + g[1]) * g[2])),
    );
  }
}
