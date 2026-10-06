import 'package:flutter/material.dart';

import '../../../core/product_search.dart';
import '../../../core/quantity_format.dart';
import '../../../models/product.dart';

/// Servis formuna eklenecek malzeme: kayıt anındaki fiyat snapshot'ı.
class ServiceMaterialSelection {
  final Product? product;
  final String name;
  final String? code;
  final String currency;
  final double unitListPrice;
  final double quantity;

  /// Katalog dışı kalemde girilen birim ve satır iskontosu.
  final String? unit;
  final double discountRate;

  const ServiceMaterialSelection({
    required this.product,
    required this.name,
    required this.code,
    required this.currency,
    required this.unitListPrice,
    this.quantity = 1,
    this.unit,
    this.discountRate = 0,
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
    final result = await showOffCatalogMaterialDialog(context);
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

/// Katalog dışı kalem: ad, miktar, birim, fiyat, para birimi (TL/USD/EUR),
/// iskonto. [initial] verilirse formdaki kalem düzenlenir. Dövizli fiyat
/// serviste günün kuruyla TL'ye çevrilir (servis her zaman TL).
Future<ServiceMaterialSelection?> showOffCatalogMaterialDialog(
  BuildContext context, {
  ServiceMaterialSelection? initial,
}) => showDialog<ServiceMaterialSelection>(
  context: context,
  builder: (_) => _ManualMaterialDialog(initial: initial),
);

class _ManualMaterialDialog extends StatefulWidget {
  final ServiceMaterialSelection? initial;

  const _ManualMaterialDialog({this.initial});

  @override
  State<_ManualMaterialDialog> createState() => _ManualMaterialDialogState();
}

class _ManualMaterialDialogState extends State<_ManualMaterialDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nameCtrl = TextEditingController(text: widget.initial?.name);
  late final _qtyCtrl = TextEditingController(
    text: formatQuantityInput(widget.initial?.quantity ?? 1),
  );
  late final _unitCtrl = TextEditingController(
    text: widget.initial?.unit ?? 'Adet',
  );
  late final _priceCtrl = TextEditingController(
    text: widget.initial == null
        ? ''
        : formatQuantityInput(widget.initial!.unitListPrice),
  );
  late final _discountCtrl = TextEditingController(
    text: formatQuantityInput(widget.initial?.discountRate ?? 0),
  );
  late String _currency = widget.initial?.currency ?? 'TRY';

  @override
  void dispose() {
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    _unitCtrl.dispose();
    _priceCtrl.dispose();
    _discountCtrl.dispose();
    super.dispose();
  }

  static double? _number(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.initial == null
            ? 'Katalog dışı malzeme'
            : 'Katalog dışı malzemeyi düzenle',
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const ValueKey('off_catalog_name'),
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Malzeme adı'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Ad zorunlu' : null,
              ),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('off_catalog_qty'),
                      controller: _qtyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Miktar'),
                      validator: (_) =>
                          (_number(_qtyCtrl) ?? 0) <= 0 ? 'Miktar girin' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('off_catalog_unit'),
                      controller: _unitCtrl,
                      maxLength: 32,
                      decoration: const InputDecoration(
                        labelText: 'Birim',
                        counterText: '',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                key: const ValueKey('off_catalog_currency'),
                segments: const [
                  ButtonSegment(value: 'TRY', label: Text('TL')),
                  ButtonSegment(value: 'USD', label: Text('USD')),
                  ButtonSegment(value: 'EUR', label: Text('EUR')),
                ],
                selected: {_currency},
                style: const ButtonStyle(
                  minimumSize: WidgetStatePropertyAll(Size(0, 48)),
                ),
                onSelectionChanged: (s) => setState(() => _currency = s.first),
              ),
              TextFormField(
                key: const ValueKey('off_catalog_price'),
                controller: _priceCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText:
                      'Birim fiyat (${_currency == 'TRY' ? 'TL' : _currency}, KDV hariç)',
                  helperText: _currency == 'TRY'
                      ? null
                      : 'Serviste günün kuruyla TL\'ye çevrilir',
                ),
                validator: (_) => (_number(_priceCtrl) ?? -1) < 0
                    ? 'Geçerli fiyat girin'
                    : null,
              ),
              TextFormField(
                key: const ValueKey('off_catalog_discount'),
                controller: _discountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'İskonto (%)'),
                validator: (_) {
                  final v = _number(_discountCtrl);
                  return v == null || v < 0 || v > 100 ? '0–100 arası' : null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          key: const ValueKey('off_catalog_save'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final unit = _unitCtrl.text.trim();
            Navigator.of(context).pop(
              ServiceMaterialSelection(
                product: null,
                name: _nameCtrl.text.trim(),
                code: null,
                currency: _currency,
                unitListPrice: _number(_priceCtrl)!,
                quantity: _number(_qtyCtrl)!,
                unit: unit.isEmpty ? null : unit,
                discountRate: _number(_discountCtrl)!,
              ),
            );
          },
          child: Text(widget.initial == null ? 'Ekle' : 'Kaydet'),
        ),
      ],
    );
  }
}
