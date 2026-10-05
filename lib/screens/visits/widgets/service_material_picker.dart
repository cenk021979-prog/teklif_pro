import 'package:flutter/material.dart';

import '../../../core/product_search.dart';
import '../../../models/product.dart';

/// Servis formuna eklenecek malzeme: kayıt anındaki fiyat snapshot'ı.
class ServiceMaterialSelection {
  final Product? product;
  final String name;
  final String? code;
  final String currency;
  final double unitListPrice;
  final double quantity;

  const ServiceMaterialSelection({
    required this.product,
    required this.name,
    required this.code,
    required this.currency,
    required this.unitListPrice,
    this.quantity = 1,
  });

  /// Kayıtlı satış fiyatı: liste fiyatı (kendi para birimi), yoksa servis USD.
  factory ServiceMaterialSelection.fromProduct(Product product) {
    final currency = product.priceCurrency.toUpperCase();
    final hasList =
        (product.listPrice ?? 0) > 0 &&
        const ['USD', 'EUR', 'TRY'].contains(currency);
    return ServiceMaterialSelection(
      product: product,
      name: product.shortLabel,
      code: Product.cleanCode(product.presentationCode),
      currency: hasList ? currency : 'USD',
      unitListPrice: hasList ? product.listPrice! : product.servicePriceUsd,
    );
  }
}

String formatMaterialPrice(double value, String currency) {
  final text = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2).replaceAll('.', ',');
  return '$text ${currency == 'TRY' ? 'TL' : currency}';
}

/// "Servis Malzemesi Ekle": önce servis malzemeleri, istenirse tüm katalog.
/// Katalog ürünü servis malzemesi yapılabilir (mükerrer ürün oluşmaz).
Future<ServiceMaterialSelection?> showServiceMaterialPicker(
  BuildContext context, {
  required List<Product> products,
  required Future<void> Function(Product product) onMarkServiceMaterial,
}) {
  return showModalBottomSheet<ServiceMaterialSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ServiceMaterialSheet(
      products: products,
      onMarkServiceMaterial: onMarkServiceMaterial,
    ),
  );
}

class _ServiceMaterialSheet extends StatefulWidget {
  final List<Product> products;
  final Future<void> Function(Product product) onMarkServiceMaterial;

  const _ServiceMaterialSheet({
    required this.products,
    required this.onMarkServiceMaterial,
  });

  @override
  State<_ServiceMaterialSheet> createState() => _ServiceMaterialSheetState();
}

class _ServiceMaterialSheetState extends State<_ServiceMaterialSheet> {
  final _searchCtrl = TextEditingController();
  late bool _serviceOnly = widget.products.any(
    (product) => product.isServiceMaterial,
  );
  final Set<int> _marking = {};
  final Set<int> _marked = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isServiceMaterial(Product p) =>
      p.isServiceMaterial || _marked.contains(p.id);

  List<Product> get _visible {
    final query = _searchCtrl.text.trim();
    final pool = widget.products.where(
      (p) => p.isActive && (!_serviceOnly || _isServiceMaterial(p)),
    );
    final matches = query.isEmpty
        ? pool
        : pool.where((p) => matchesProductSearch(p, query));
    return matches.take(80).toList();
  }

  Future<void> _mark(Product product) async {
    final id = product.id;
    setState(() => _marking.add(id));
    try {
      await widget.onMarkServiceMaterial(product);
      if (mounted) setState(() => _marked.add(id));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Servis malzemesi işaretlenemedi')),
        );
      }
    } finally {
      if (mounted) setState(() => _marking.remove(id));
    }
  }

  Future<void> _manualEntry() async {
    final result = await showDialog<ServiceMaterialSelection>(
      context: context,
      builder: (_) => const _ManualMaterialDialog(),
    );
    if (result != null && mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final serviceCount = widget.products
        .where((p) => p.isActive && _isServiceMaterial(p))
        .length;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 12,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Servis Malzemesi Ekle',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('service_material_search'),
              controller: _searchCtrl,
              autofocus: false,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Adaptör, RJ45, HDD, switch…',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: true,
                  label: Text('Servis malzemeleri ($serviceCount)'),
                ),
                const ButtonSegment(value: false, label: Text('Tüm katalog')),
              ],
              selected: {_serviceOnly},
              onSelectionChanged: (s) => setState(() => _serviceOnly = s.first),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Text(
                        _serviceOnly
                            ? 'Servis malzemesi yok. "Tüm katalog"dan seçip '
                                  'servis malzemesi olarak işaretleyin.'
                            : 'Eşleşen ürün yok.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final product = visible[i];
                        final selection = ServiceMaterialSelection.fromProduct(
                          product,
                        );
                        final id = product.id;
                        return ListTile(
                          key: ValueKey('service_material_${product.id}'),
                          title: Text(selection.name),
                          subtitle: Text(
                            [
                              if ((selection.code ?? '').isNotEmpty)
                                selection.code!,
                              selection.unitListPrice > 0
                                  ? formatMaterialPrice(
                                      selection.unitListPrice,
                                      selection.currency,
                                    )
                                  : 'Fiyat yok',
                            ].join(' · '),
                          ),
                          trailing: _isServiceMaterial(product)
                              ? const Icon(
                                  Icons.home_repair_service_outlined,
                                  semanticLabel: 'Servis malzemesi',
                                )
                              : IconButton(
                                  tooltip: 'Servis malzemelerine ekle',
                                  icon: _marking.contains(id)
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.bookmark_add_outlined),
                                  onPressed: () => _mark(product),
                                ),
                          onTap: () => Navigator.of(context).pop(selection),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('service_material_manual'),
              onPressed: _manualEntry,
              icon: const Icon(Icons.edit_note_outlined),
              label: const Text('Katalog dışı malzeme'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManualMaterialDialog extends StatefulWidget {
  const _ManualMaterialDialog();

  @override
  State<_ManualMaterialDialog> createState() => _ManualMaterialDialogState();
}

class _ManualMaterialDialogState extends State<_ManualMaterialDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  double? get _price =>
      double.tryParse(_priceCtrl.text.trim().replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Katalog dışı malzeme'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Malzeme adı'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Ad zorunlu' : null,
            ),
            TextFormField(
              controller: _priceCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Birim fiyat (TL, KDV hariç)',
              ),
              validator: (_) => (_price == null || _price! < 0)
                  ? 'Geçerli fiyat girin'
                  : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              ServiceMaterialSelection(
                product: null,
                name: _nameCtrl.text.trim(),
                code: null,
                currency: 'TRY',
                unitListPrice: _price!,
              ),
            );
          },
          child: const Text('Ekle'),
        ),
      ],
    );
  }
}
