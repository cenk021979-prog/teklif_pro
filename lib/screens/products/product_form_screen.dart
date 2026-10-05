import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../core/local_product_image_store.dart';
import '../../core/product_image_path.dart';
import '../../models/product.dart';
import '../../providers/product_provider.dart';
import '../../widgets/products/product_image.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';

class ProductFormScreen extends StatefulWidget {
  final int? productId;
  final String? returnTo;

  /// Görsel seçme/kaydetme deposu. Varsayılan: uygulama genel deposu.
  final ProductImageStore? imageStore;

  const ProductFormScreen({
    super.key,
    this.productId,
    this.returnTo,
    this.imageStore,
  });

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  static const _wideBreakpoint = 900.0;

  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _subCategoryCtrl = TextEditingController();
  final _deviceTypeCtrl = TextEditingController();
  final _technologyCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  final _supplierCtrl = TextEditingController();
  final _listPriceCtrl = TextEditingController();
  final _servicePriceCtrl = TextEditingController();
  final _sitePriceCtrl = TextEditingController();
  final _vatRateCtrl = TextEditingController(text: '20');
  final _stockCtrl = TextEditingController(text: '0');
  final _reorderCtrl = TextEditingController(text: '0');
  final _offerCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();

  String _productType = 'inventory';
  String _unit = 'Adet';
  String _currency = 'USD';
  bool _trackInventory = true;
  bool _isServiceMaterial = false;
  bool _isActive = true;
  bool _saving = false;
  Product? _currentProduct;

  /// Bu oturumda seçilen ve henüz kaydedilmemiş yeni görsel (`local:<dosya>`).
  String? _pendingImageRef;

  /// Kayıtlı özel görselin kaldırılıp katalog orijinaline dönülmesi istendi.
  bool _clearImageOverride = false;

  static const _typeLabels = <String, String>{
    'inventory': 'Stoklu Ürün',
    'service': 'Hizmet',
    'consumable': 'Sarf Malzeme',
    'spare_part': 'Yedek Parça',
  };

  static const _unitOptions = <String>[
    'Adet',
    'Metre',
    'Kg',
    'Litre',
    'Kutu',
    'Paket',
    'Takım',
    'Saat',
    'Gün',
  ];

  static const _currencyOptions = <String>['USD', 'EUR', 'TRY'];

  bool get _isEdit => widget.productId != null;

  ProductImageStore get _imageStore =>
      widget.imageStore ?? ProductImageStore.current;

  /// Dahili import/seed SKU'su: kullanıcıya gösterilmez, düzenlenmez ve
  /// kaydederken asla gönderilmez.
  bool get _hasInternalSku => _currentProduct?.hasInternalSku ?? false;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final provider = context.read<ProductProvider>();
        if (provider.items.isEmpty) {
          await provider.load();
        }
        if (!mounted) return;
        final product = provider.items
            .where((item) => item.id == widget.productId)
            .firstOrNull;
        if (product != null) {
          _bindProduct(product);
        }
      });
    }
  }

  void _bindProduct(Product product) {
    setState(() {
      _currentProduct = product;
      _nameCtrl.text = product.name;
      _displayNameCtrl.text = product.displayName ?? '';
      _brandCtrl.text = product.brand ?? '';
      _modelCtrl.text = product.hasInternalSku
          ? product.presentationCode
          : product.sku;
      _categoryCtrl.text = product.category ?? '';
      _subCategoryCtrl.text = product.subCategory ?? '';
      _deviceTypeCtrl.text = product.deviceType ?? '';
      _technologyCtrl.text = product.technology ?? '';
      _barcodeCtrl.text = product.barcode ?? '';
      _supplierCtrl.text = product.supplier ?? '';
      _listPriceCtrl.text = product.listPrice == null
          ? ''
          : _formatNumber(product.listPrice!);
      _servicePriceCtrl.text = _formatNumber(product.servicePriceUsd);
      _sitePriceCtrl.text = _formatNumber(product.sitePriceUsd);
      _vatRateCtrl.text = _formatNumber(product.vatRate);
      _stockCtrl.text = _formatNumber(product.stockQuantity);
      _reorderCtrl.text = _formatNumber(product.reorderLevel);
      _offerCtrl.text = product.offerDescription ?? '';
      _descriptionCtrl.text = product.description ?? '';
      _productType = product.productType;
      _unit = product.unit;
      _currency = product.priceCurrency;
      _trackInventory = product.trackInventory;
      _isServiceMaterial = product.isServiceMaterial;
      _isActive = product.isActive;
    });
  }

  @override
  void dispose() {
    for (final controller in [
      _nameCtrl,
      _displayNameCtrl,
      _brandCtrl,
      _modelCtrl,
      _categoryCtrl,
      _subCategoryCtrl,
      _deviceTypeCtrl,
      _technologyCtrl,
      _barcodeCtrl,
      _supplierCtrl,
      _listPriceCtrl,
      _servicePriceCtrl,
      _sitePriceCtrl,
      _vatRateCtrl,
      _stockCtrl,
      _reorderCtrl,
      _offerCtrl,
      _descriptionCtrl,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return NumberFormat('0.##', 'en_US').format(value);
  }

  double _parseNumber(TextEditingController controller) {
    return double.tryParse(controller.text.trim().replaceAll(',', '.')) ?? 0;
  }

  double? _parseNullableNumber(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    return double.tryParse(text.replaceAll(',', '.'));
  }

  String? _trimOrNull(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  String? _validateNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    return double.tryParse(value.trim().replaceAll(',', '.')) == null
        ? 'Geçerli bir sayı girin'
        : null;
  }

  static String _norm(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// Teklif açıklaması ürün adıyla aynıysa uyarır (engellemez): aynı metin iki
  /// alanda tekrarlanmamalı.
  bool get _offerDuplicatesName {
    final offer = _norm(_offerCtrl.text);
    if (offer.isEmpty) return false;
    return offer == _norm(_nameCtrl.text) ||
        offer == _norm(_displayNameCtrl.text);
  }

  // ── Görsel ────────────────────────────────────────────────────────────────

  bool get _currentHasLocalImage =>
      _currentProduct != null &&
      productImageSources(
        _currentProduct!,
      ).any((source) => productLocalImageName(source) != null);

  bool get _hasImageOverride =>
      _pendingImageRef != null ||
      (!_clearImageOverride && _currentHasLocalImage);

  List<String?> get _previewSources {
    final base = _currentProduct == null
        ? <String?>[]
        : productImageSources(_currentProduct!);
    final catalogOnly = base
        .where((source) => productLocalImageName(source) == null)
        .toList();
    if (_pendingImageRef != null) return [_pendingImageRef, ...catalogOnly];
    if (_clearImageOverride) return catalogOnly;
    return base;
  }

  Future<void> _pickImage() async {
    try {
      final ref = await _imageStore.pickAndStore();
      if (ref == null || !mounted) return;
      setState(() {
        _pendingImageRef = ref;
        _clearImageOverride = false;
      });
    } on ProductImageException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(buildErrorSnackBar(e.message));
    }
  }

  /// Yalnız özel görsel referansını kaldırır; katalog orijinaline geri döner.
  /// Disk üzerindeki hiçbir dosya silinmez.
  void _removeImageOverride() {
    setState(() {
      _pendingImageRef = null;
      _clearImageOverride = _currentHasLocalImage;
    });
  }

  // ── Kaydetme ──────────────────────────────────────────────────────────────

  Map<String, dynamic> _buildPayload() {
    final data = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'product_type': _productType,
      'brand': _trimOrNull(_brandCtrl),
      'display_name': _trimOrNull(_displayNameCtrl),
      'category': _trimOrNull(_categoryCtrl),
      'sub_category': _trimOrNull(_subCategoryCtrl),
      'device_type': _trimOrNull(_deviceTypeCtrl),
      'technology': _trimOrNull(_technologyCtrl),
      'barcode': _trimOrNull(_barcodeCtrl),
      'supplier': _trimOrNull(_supplierCtrl),
      'unit': _unit,
      'price_currency': _currency,
      'list_price': _parseNullableNumber(_listPriceCtrl),
      'service_price_usd': _parseNumber(_servicePriceCtrl),
      'site_price_usd': _parseNumber(_sitePriceCtrl),
      'vat_rate': _parseNumber(_vatRateCtrl),
      'track_inventory': _trackInventory,
      'is_service_material': _isServiceMaterial,
      'stock_quantity': _trackInventory ? _parseNumber(_stockCtrl) : 0,
      'reorder_level': _trackInventory ? _parseNumber(_reorderCtrl) : 0,
      'offer_description': _trimOrNull(_offerCtrl),
      'description': _trimOrNull(_descriptionCtrl),
      'is_active': _isActive,
    };
    // Model kodu, temiz SKU alanıdır. Dahili SKU'ya asla dokunulmaz.
    final model = _modelCtrl.text.trim();
    if (!_hasInternalSku && model.isNotEmpty) {
      data['sku'] = model;
    }
    if (_pendingImageRef != null) {
      data['image_url'] = _pendingImageRef;
    } else if (_clearImageOverride) {
      data['image_url'] = null;
    }
    return data;
  }

  Map<String, dynamic> _snapshotOf(Product p) => {
    'name': p.name,
    'product_type': p.productType,
    'sku': p.sku,
    'brand': _blankToNull(p.brand),
    'display_name': _blankToNull(p.displayName),
    'category': _blankToNull(p.category),
    'sub_category': _blankToNull(p.subCategory),
    'device_type': _blankToNull(p.deviceType),
    'technology': _blankToNull(p.technology),
    'barcode': _blankToNull(p.barcode),
    'supplier': _blankToNull(p.supplier),
    'unit': p.unit,
    'price_currency': p.priceCurrency,
    'list_price': p.listPrice,
    'service_price_usd': p.servicePriceUsd,
    'site_price_usd': p.sitePriceUsd,
    'vat_rate': p.vatRate,
    'track_inventory': p.trackInventory,
    'is_service_material': p.isServiceMaterial,
    'stock_quantity': p.stockQuantity,
    'reorder_level': p.reorderLevel,
    'offer_description': _blankToNull(p.offerDescription),
    'description': _blankToNull(p.description),
    'is_active': p.isActive,
    'image_url': _blankToNull(p.imageUrl),
  };

  static String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static bool _sameValue(Object? a, Object? b) {
    if (a is num && b is num) return (a - b).abs() < 1e-9;
    return a == b;
  }

  /// Düzenlemede yalnız kullanıcının gerçekten değiştirdiği alanlar gönderilir;
  /// dokunulmayan alanlar (ve dahili SKU) sunucuda olduğu gibi kalır.
  Map<String, dynamic> _changedOnly(
    Map<String, dynamic> data,
    Product original,
  ) {
    final before = _snapshotOf(original);
    return {
      for (final entry in data.entries)
        if (!_sameValue(entry.value, before[entry.key])) entry.key: entry.value,
    };
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    try {
      final provider = context.read<ProductProvider>();
      final data = _buildPayload();
      if (_isEdit) {
        final original = _currentProduct;
        if (original == null) return;
        final changes = _changedOnly(data, original);
        if (changes.isNotEmpty) {
          await provider.update(widget.productId!, changes);
        }
      } else {
        data.removeWhere((key, value) => value == null);
        await provider.create(data);
      }

      if (mounted) {
        context.go(widget.returnTo ?? '/products');
      }
    } catch (e) {
      if (mounted) {
        final detail = parseApiError(e);
        ScaffoldMessenger.of(context).showSnackBar(
          buildErrorSnackBar(
            detail.isEmpty
                ? 'Ürün kaydedilemedi'
                : 'Ürün kaydedilemedi: $detail',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _cancel() => context.go(widget.returnTo ?? '/products');

  // ── Alan yardımcıları ─────────────────────────────────────────────────────

  InputDecoration _dec(String label, {String? hint, String? helper}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 2,
        isDense: true,
      );

  Widget _numberField(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: _dec(label),
        validator: _validateNumber,
      );

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> options,
    required ValueChanged<String> onChanged,
    Map<String, String> labels = const {},
  }) {
    final values = options.contains(value) ? options : [...options, value];
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: _dec(label),
      items: [
        for (final option in values)
          DropdownMenuItem(
            value: option,
            child: Text(labels[option] ?? option),
          ),
      ],
      onChanged: (selected) {
        if (selected != null) onChanged(selected);
      },
    );
  }

  Widget _spaced(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        children[i],
      ],
    ],
  );

  // ── Bölümler ──────────────────────────────────────────────────────────────

  Widget _identitySection() {
    return _FormSection(
      title: 'Kimlik',
      icon: Icons.badge_outlined,
      child: _spaced([
        AdaptiveFieldRow(
          maxColumns: 2,
          minItemWidth: 220,
          spacing: 12,
          children: [
            TextFormField(
              controller: _brandCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: _dec('Marka', hint: 'ör: Hikvision'),
            ),
            TextFormField(
              controller: _modelCtrl,
              readOnly: _hasInternalSku,
              textCapitalization: TextCapitalization.characters,
              decoration: _dec(
                'Model Kodu',
                hint: 'ör: DS-2CD1023G2-LIUF',
                helper: _hasInternalSku
                    ? 'Ürün adındaki model kodundan alınır. Dahili kayıt kodu korunur.'
                    : (_isEdit ? null : 'Boş bırakılırsa otomatik üretilir'),
              ),
              validator: (value) =>
                  _isEdit &&
                      !_hasInternalSku &&
                      _currentProduct != null &&
                      (value == null || value.trim().isEmpty)
                  ? 'Model kodu boş bırakılamaz'
                  : null,
            ),
          ],
        ),
        AdaptiveFieldRow(
          maxColumns: 2,
          minItemWidth: 220,
          spacing: 12,
          children: [
            TextFormField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: _dec('Ürün Adı'),
              onChanged: (_) => setState(() {}),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Ürün adı zorunlu'
                  : null,
            ),
            TextFormField(
              controller: _displayNameCtrl,
              decoration: _dec(
                'Kısa Ürün Adı',
                hint: 'ör: 2 MP Bullet IP Kamera',
                helper: 'Katalogda ve ürün seçiminde modelin yanında görünür',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        AdaptiveFieldRow(
          maxColumns: 2,
          minItemWidth: 220,
          spacing: 12,
          children: [
            _dropdown(
              label: 'Ürün Tipi',
              value: _productType,
              options: _typeLabels.keys.toList(),
              labels: _typeLabels,
              onChanged: (value) => setState(() {
                _productType = value;
                if (value == 'service') {
                  _trackInventory = false;
                  _unit = _unit == 'Adet' ? 'Saat' : _unit;
                }
              }),
            ),
            TextFormField(
              controller: _categoryCtrl,
              decoration: _dec('Ana Kategori', hint: 'ör: Kamera, Alarm'),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        _TaxonomySuggestions(
          suggestions: Product.subCategories.keys.toList(),
          controller: _categoryCtrl,
          onTap: (v) => setState(() => _categoryCtrl.text = v),
        ),
        AdaptiveFieldRow(
          maxColumns: 2,
          minItemWidth: 220,
          spacing: 12,
          children: [
            TextFormField(
              controller: _subCategoryCtrl,
              decoration: _dec('Alt Kategori', hint: 'ör: IP, Analog, NVR'),
              onChanged: (_) => setState(() {}),
            ),
            TextFormField(
              controller: _deviceTypeCtrl,
              decoration: _dec('Cihaz Tipi', hint: 'ör: Bullet, Dome, PTZ'),
            ),
          ],
        ),
        _TaxonomySuggestions(
          suggestions: Product.subCategories[_categoryCtrl.text.trim()] ?? [],
          controller: _subCategoryCtrl,
          onTap: (v) => setState(() => _subCategoryCtrl.text = v),
        ),
        AdaptiveFieldRow(
          maxColumns: 2,
          minItemWidth: 220,
          spacing: 12,
          children: [
            TextFormField(
              controller: _technologyCtrl,
              decoration: _dec(
                'Teknoloji / Bağlantı',
                hint: 'ör: PoE, Wiegand',
              ),
            ),
            TextFormField(
              controller: _barcodeCtrl,
              keyboardType: TextInputType.number,
              decoration: _dec('Barkod / GTIN'),
            ),
          ],
        ),
        _TaxonomySuggestions(
          suggestions: Product.technologies[_categoryCtrl.text.trim()] ?? [],
          controller: _technologyCtrl,
          onTap: (v) => setState(() => _technologyCtrl.text = v),
        ),
      ]),
    );
  }

  Widget _imageSection() {
    final sources = _previewSources;
    final hasImage = resolveProductImage(sources, store: _imageStore) != null;
    final product = _currentProduct;
    return _FormSection(
      title: 'Ürün Görseli',
      icon: Icons.photo_outlined,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (hasImage) ...[
            ProductImageBox(
              key: const Key('product-image-preview'),
              sources: sources,
              semanticsLabel: 'Ürün görseli önizleme',
              representative:
                  !_hasImageOverride &&
                  (product?.hasRepresentativeImage ?? false),
              size: 88,
              showPlaceholder: false,
              store: _imageStore,
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!hasImage)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Bu ürün için görsel eklenmedi.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMedium,
                      ),
                    ),
                  ),
                if (_imageStore.supported)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('product-image-pick'),
                        onPressed: _pickImage,
                        icon: const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 18,
                        ),
                        label: Text(
                          hasImage ? 'Görseli Değiştir' : 'Görsel Ekle',
                        ),
                      ),
                      if (_hasImageOverride)
                        TextButton.icon(
                          key: const Key('product-image-remove'),
                          onPressed: _removeImageOverride,
                          icon: const Icon(Icons.undo_rounded, size: 18),
                          label: const Text('Özel Görseli Kaldır'),
                        ),
                    ],
                  )
                else
                  const Text(
                    'Bu platformda ürün görseli eklenemiyor.',
                    style: TextStyle(fontSize: 12, color: AppTheme.textMedium),
                  ),
                if (_hasImageOverride)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Yeni görsel kaydedildiğinde katalog orijinalinin yerine geçer.',
                      style: TextStyle(fontSize: 11, color: AppTheme.textLight),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pricingSection() {
    return _FormSection(
      title: 'Fiyat / Birim',
      icon: Icons.payments_outlined,
      child: _spaced([
        AdaptiveFieldRow(
          maxColumns: 2,
          minItemWidth: 150,
          spacing: 12,
          children: [
            _dropdown(
              label: 'Birim',
              value: _unit,
              options: _unitOptions,
              onChanged: (value) => setState(() => _unit = value),
            ),
            _dropdown(
              label: 'Para Birimi',
              value: _currency,
              options: _currencyOptions,
              onChanged: (value) => setState(() => _currency = value),
            ),
          ],
        ),
        AdaptiveFieldRow(
          maxColumns: 2,
          minItemWidth: 150,
          spacing: 12,
          children: [
            _numberField(_listPriceCtrl, 'Liste Fiyatı ($_currency)'),
            _numberField(_vatRateCtrl, 'KDV Oranı (%)'),
            _numberField(_servicePriceCtrl, 'Servis Fiyatı ($_currency)'),
            _numberField(_sitePriceCtrl, 'Site Fiyatı ($_currency)'),
          ],
        ),
        const Text(
          'Fiyatlar KDV hariçtir. TL karşılıklar teklifte güncel kurla hesaplanır.',
          style: TextStyle(fontSize: 11, color: AppTheme.textLight),
        ),
      ]),
    );
  }

  Widget _stockSection() {
    return _FormSection(
      title: 'Stok / Diğer',
      icon: Icons.inventory_outlined,
      child: _spaced([
        SwitchListTile.adaptive(
          value: _trackInventory,
          onChanged: (value) => setState(() => _trackInventory = value),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Stok takibi açık'),
        ),
        SwitchListTile.adaptive(
          key: const ValueKey('product_service_material'),
          value: _isServiceMaterial,
          onChanged: (value) => setState(() => _isServiceMaterial = value),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Servis malzemesi'),
          subtitle: const Text('Servis formundaki malzeme listesinde öncelikli'),
        ),
        if (_trackInventory)
          AdaptiveFieldRow(
            maxColumns: 2,
            minItemWidth: 150,
            spacing: 12,
            children: [
              _numberField(_stockCtrl, 'Mevcut Stok'),
              _numberField(_reorderCtrl, 'Kritik Stok Seviyesi'),
            ],
          ),
        TextFormField(controller: _supplierCtrl, decoration: _dec('Tedarikçi')),
        SwitchListTile.adaptive(
          value: _isActive,
          onChanged: (value) => setState(() => _isActive = value),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Ürün aktif'),
          subtitle: const Text(
            'Pasif ürünler yeni tekliflerde seçilmez.',
            style: TextStyle(fontSize: 11),
          ),
        ),
      ]),
    );
  }

  Widget _descriptionSection() {
    return _FormSection(
      title: 'Açıklama',
      icon: Icons.notes_outlined,
      child: _spaced([
        TextFormField(
          controller: _offerCtrl,
          maxLines: 2,
          onChanged: (_) => setState(() {}),
          decoration: _dec(
            'Kısa Teklif Açıklaması',
            helper: _offerDuplicatesName
                ? 'Ürün adıyla aynı metin. Teklifte tekrar edilmez; ayrı bir açıklama yazmanız önerilir.'
                : 'Teklif kaleminde ürün adının altında görünür.',
          ),
        ),
        TextFormField(
          controller: _descriptionCtrl,
          maxLines: 4,
          decoration: _dec(
            'Teknik Açıklama',
            helper:
                'Teknik notlar ve detaylar; teklif kalemine otomatik eklenmez.',
          ),
        ),
      ]),
    );
  }

  Widget _header() {
    final product = _currentProduct;
    return Row(
      children: [
        Expanded(
          child: Text(
            product == null
                ? (_isEdit ? 'Ürün yükleniyor…' : 'Yeni ürün veya hizmet')
                : product.selectionLabel,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.textDark,
            ),
          ),
        ),
        if (product != null && !product.isActive)
          const Chip(
            label: Text('Pasif'),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }

  Widget _footer() {
    final canSave = !_saving && (!_isEdit || _currentProduct != null);
    return Material(
      elevation: 8,
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          // Wrap: dar pencerede düğmeler alt satıra iner; taşma olmaz.
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              TextButton(
                key: const Key('product-cancel-button'),
                style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _saving ? null : _cancel,
                child: const Text('İptal'),
              ),
              FilledButton.icon(
                key: const Key('product-save-button'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: canSave ? _submit : null,
                icon: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        _isEdit
                            ? Icons.save_outlined
                            : Icons.inventory_2_outlined,
                      ),
                label: Text(_isEdit ? 'Ürünü Güncelle' : 'Ürünü Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppOperationAppBar(
        title: _isEdit ? 'Ürünü Düzenle' : 'Yeni Ürün',
        parentTitle: 'Ürünler',
        parentRoute: '/products',
      ),
      bottomNavigationBar: _footer(),
      body: Form(
        key: _formKey,
        child: AppScrollableBody(
          maxWidth: 1180,
          children: [
            _header(),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= _wideBreakpoint) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          children: [
                            _identitySection(),
                            const SizedBox(height: 12),
                            _descriptionSection(),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 2,
                        child: Column(
                          children: [
                            _imageSection(),
                            const SizedBox(height: 12),
                            _pricingSection(),
                            const SizedBox(height: 12),
                            _stockSection(),
                          ],
                        ),
                      ),
                    ],
                  );
                }
                return Column(
                  children: [
                    _identitySection(),
                    const SizedBox(height: 12),
                    _imageSection(),
                    const SizedBox(height: 12),
                    _pricingSection(),
                    const SizedBox(height: 12),
                    _stockSection(),
                    const SizedBox(height: 12),
                    _descriptionSection(),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _FormSection({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppTheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _TaxonomySuggestions extends StatelessWidget {
  final List<String> suggestions;
  final TextEditingController controller;
  final ValueChanged<String> onTap;

  const _TaxonomySuggestions({
    required this.suggestions,
    required this.controller,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final current = controller.text.trim();
    final visible = suggestions
        .where((s) => s.toLowerCase() != current.toLowerCase())
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final s in visible)
          InkWell(
            onTap: () => onTap(s),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF3F9),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFD0DFF0)),
              ),
              child: Text(
                s,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF2C5282),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
