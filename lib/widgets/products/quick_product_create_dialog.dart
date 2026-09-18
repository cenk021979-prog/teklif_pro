import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../models/product.dart';
import '../../providers/product_provider.dart';

/// Opens the [QuickProductCreateDialog] and returns the created or selected [Product],
/// or null if cancelled.
Future<Product?> showQuickProductCreateDialog(
  BuildContext context, {
  String? initialName,
  double? initialPrice,
  String? initialUnit,
  double? initialVatRate,
}) {
  return showDialog<Product>(
    context: context,
    barrierDismissible: false,
    builder: (_) => QuickProductCreateDialog(
      initialName: initialName,
      initialPrice: initialPrice,
      initialUnit: initialUnit,
      initialVatRate: initialVatRate,
    ),
  );
}

class QuickProductCreateDialog extends StatefulWidget {
  final String? initialName;
  final double? initialPrice;
  final String? initialUnit;
  final double? initialVatRate;

  const QuickProductCreateDialog({
    super.key,
    this.initialName,
    this.initialPrice,
    this.initialUnit,
    this.initialVatRate,
  });

  @override
  State<QuickProductCreateDialog> createState() =>
      _QuickProductCreateDialogState();
}

class _QuickProductCreateDialogState extends State<QuickProductCreateDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _skuCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _vatCtrl;
  late final TextEditingController _brandCtrl;
  late final TextEditingController _categoryCtrl;

  bool _saving = false;
  String? _errorMessage;
  Product? _matchedDuplicate;
  bool _duplicateAcknowledged = false;

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName ?? '');
    _skuCtrl = TextEditingController();
    _priceCtrl = TextEditingController(
      text: widget.initialPrice != null
          ? _formatNumber(widget.initialPrice!)
          : '',
    );
    _unitCtrl = TextEditingController(
      text: (widget.initialUnit != null && widget.initialUnit!.trim().isNotEmpty)
          ? widget.initialUnit!.trim()
          : 'Adet',
    );
    _vatCtrl = TextEditingController(
      text: widget.initialVatRate != null
          ? _formatNumber(widget.initialVatRate!)
          : '20',
    );
    _brandCtrl = TextEditingController();
    _categoryCtrl = TextEditingController();

    _nameCtrl.addListener(_onNameOrBrandChanged);
    _brandCtrl.addListener(_onNameOrBrandChanged);

    // Initial duplicate check if initialName was provided
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onNameOrBrandChanged();
    });
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onNameOrBrandChanged);
    _brandCtrl.removeListener(_onNameOrBrandChanged);
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _priceCtrl.dispose();
    _unitCtrl.dispose();
    _vatCtrl.dispose();
    _brandCtrl.dispose();
    _categoryCtrl.dispose();
    super.dispose();
  }

  void _onNameOrBrandChanged() {
    final products = context.read<ProductProvider>().items;
    final duplicate = _findExactDuplicate(products);
    if (duplicate?.id != _matchedDuplicate?.id) {
      setState(() {
        _matchedDuplicate = duplicate;
        _duplicateAcknowledged = false;
      });
    }
  }

  Product? _findExactDuplicate(List<Product> products) {
    final name = _nameCtrl.text.trim().toLowerCase();
    if (name.isEmpty) return null;
    final brand = _brandCtrl.text.trim().toLowerCase();

    for (final p in products) {
      final pName = p.name.trim().toLowerCase();
      final pBrand = (p.brand ?? '').trim().toLowerCase();

      if (brand.isNotEmpty) {
        if (pBrand == brand && pName == name) {
          return p;
        }
      } else {
        if (pName == name) {
          return p;
        }
      }
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final priceVal = double.tryParse(_priceCtrl.text.replaceAll(',', '.'));
    final vatVal = double.tryParse(_vatCtrl.text.replaceAll(',', '.'));

    // Strictly send only quick-create supported fields
    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
    };
    if (_skuCtrl.text.trim().isNotEmpty) {
      payload['sku'] = _skuCtrl.text.trim();
    }
    if (priceVal != null) {
      payload['service_price_usd'] = priceVal;
    }
    if (_unitCtrl.text.trim().isNotEmpty) {
      payload['unit'] = _unitCtrl.text.trim();
    }
    if (vatVal != null) {
      payload['vat_rate'] = vatVal;
    }
    if (_brandCtrl.text.trim().isNotEmpty) {
      payload['brand'] = _brandCtrl.text.trim();
    }
    if (_categoryCtrl.text.trim().isNotEmpty) {
      payload['category'] = _categoryCtrl.text.trim();
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final provider = context.read<ProductProvider>();
      final createdProduct = await provider.create(payload);
      if (mounted) {
        Navigator.of(context).pop(createdProduct);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorMessage = parseApiError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.inventory_2_outlined,
                        color: AppTheme.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hızlı Ürün Oluştur',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textDark,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Teklif formundan ayrılmadan kataloğa yeni ürün ekleyin.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.textMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: AppTheme.textMedium),
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(null),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Error message banner
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.danger.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppTheme.danger,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: AppTheme.danger,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Non-blocking duplicate warning
                if (_matchedDuplicate != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFFD566)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: Color(0xFFD48806),
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Kayıtlı benzer ürün bulundu',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF874D00),
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Bu isimde bir ürün katalogda zaten mevcut:\n'
                                    '${_matchedDuplicate!.name} (SKU: ${_matchedDuplicate!.sku})',
                                    style: const TextStyle(
                                      color: Color(0xFF613400),
                                      fontSize: 12,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF874D00),
                                side: const BorderSide(
                                  color: Color(0xFFD48806),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                              ),
                              onPressed: _saving
                                  ? null
                                  : () => Navigator.of(
                                      context,
                                    ).pop(_matchedDuplicate),
                              icon: const Icon(Icons.check_circle_outline, size: 16),
                              label: const Text(
                                'Mevcut Ürünü Kullan',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _duplicateAcknowledged = true;
                                });
                              },
                              child: const Text(
                                'Yeni Olarak Devam Et',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Form fields
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ürün / Hizmet Adı *',
                    prefixIcon: Icon(Icons.inventory_2_outlined),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Ürün adı zorunludur.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _skuCtrl,
                  decoration: const InputDecoration(
                    labelText: 'SKU / Ürün Kodu (Opsiyonel)',
                    hintText: 'Boş bırakılırsa otomatik PRD-XXXXXXXX üretilir',
                    prefixIcon: Icon(Icons.qr_code_2_outlined),
                  ),
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Birim Fiyat (USD)',
                          prefixIcon: Icon(Icons.payments_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _unitCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Birim',
                          prefixIcon: Icon(Icons.straighten_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _vatCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'KDV %',
                          prefixIcon: Icon(Icons.percent_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _brandCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Marka (Opsiyonel)',
                          prefixIcon: Icon(Icons.branding_watermark_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _categoryCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Kategori (Opsiyonel)',
                          prefixIcon: Icon(Icons.category_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(null),
                      child: const Text('İptal'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_outlined, size: 18),
                      label: Text(
                        _matchedDuplicate != null && !_duplicateAcknowledged
                            ? 'Yine de Yeni Oluştur'
                            : 'Ürünü Kaydet',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
