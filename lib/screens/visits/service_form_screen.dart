import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../core/quantity_format.dart';
import '../../models/customer.dart';
import '../../models/exchange_rate_snapshot.dart';
import '../../models/product.dart';
import '../../models/visit.dart';
import '../../providers/customer_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/visit_provider.dart';
import '../../services/exchange_rate_service.dart';
import '../../services/service_photo_service.dart';
import '../../services/service_settings_service.dart';
import '../quotes/widgets/customer_picker.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';
import '../widgets/unsaved_changes_dialog.dart';
import 'widgets/service_material_picker.dart';
import 'widgets/service_photo_picker.dart';

/// TP-021 sade mobil servis formu (fiyatlandırma v2).
///
/// Gerçekleşen tarih-saat ve teknisyen sunucuda, giriş yapan kullanıcıdan
/// yazılır; formda planlanan tarih, durum, teknik personel ve şikâyet yoktur.
/// KDV personele gösterilmez, arka planda uygulanır. Ödenecek toplam backend
/// `price_service_v2` ile aynı hesaptır; kayıtta sunucu kesinleştirir.
class ServiceFormScreen extends StatefulWidget {
  final int? visitId;

  /// Testlerde sahte kamera/galeri ve fotoğraf servisi verilir.
  final ServicePhotoPicker? photoPicker;
  final ServicePhotoService? photoService;

  const ServiceFormScreen({
    super.key,
    this.visitId,
    this.photoPicker,
    this.photoService,
  });

  @override
  State<ServiceFormScreen> createState() => _ServiceFormScreenState();
}

enum _PhotoState { pending, uploading, uploaded, failed }

/// Formdaki fotoğraf: yerelde seçildi (pending) → yükleniyor → yüklendi /
/// yüklenemedi. Yüklenen fotoğrafın sunucu kaydı [remote]'dadır.
class _PhotoItem {
  final String clientUid;
  Uint8List? bytes;
  final String? fileName;
  final TextEditingController captionCtrl;
  _PhotoState state;
  ServicePhoto? remote;
  String? error;

  _PhotoItem.local({required this.bytes, required this.fileName})
    : clientUid = ServicePhotoService.newClientUid(),
      captionCtrl = TextEditingController(),
      state = _PhotoState.pending;

  _PhotoItem.remote(ServicePhoto photo)
    : clientUid = photo.clientUid,
      fileName = photo.fileName,
      captionCtrl = TextEditingController(text: photo.caption ?? ''),
      state = _PhotoState.uploaded,
      remote = photo;

  bool get needsUpload =>
      state == _PhotoState.pending || state == _PhotoState.failed;

  bool get captionChanged =>
      remote != null &&
      captionCtrl.text.trim() != (remote!.caption ?? '').trim();

  void dispose() => captionCtrl.dispose();
}

class _MaterialRow {
  final int? productId;
  final String name;
  final String? code;
  final String currency;
  double unitListPrice;
  final double discountRate;
  final TextEditingController qtyCtrl;

  _MaterialRow({
    required this.productId,
    required this.name,
    required this.code,
    required this.currency,
    required this.unitListPrice,
    this.discountRate = 0,
    double quantity = 1,
  }) : qtyCtrl = TextEditingController(text: formatQuantityInput(quantity));

  double get quantity =>
      double.tryParse(qtyCtrl.text.trim().replaceAll(',', '.')) ?? 0;

  /// Liste fiyatı → iskontolu net birim; backend ile aynı 4 ondalık yuvarlama.
  double get unitNetPrice =>
      ServicePricingV2.unitNet(unitListPrice, discountRate);

  Map<String, dynamic> toJson() => {
    if (productId != null) 'product_id': productId,
    if ((code ?? '').isNotEmpty) 'product_code': code,
    'material_name': name,
    'quantity': quantity,
    'price_currency': currency,
    'unit_list_price': unitListPrice,
    'discount_rate': discountRate,
  };

  void dispose() => qtyCtrl.dispose();
}

class _ServiceFormScreenState extends State<ServiceFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _techNotesCtrl = TextEditingController();
  final _customerNotesCtrl = TextEditingController();
  final _laborCtrl = TextEditingController();
  final _serviceDiscountCtrl = TextEditingController(text: '0');
  final _materialDiscountCtrl = TextEditingController(text: '0');
  final _rateService = ExchangeRateService();
  final _settingsService = ServiceSettingsService();
  final List<_MaterialRow> _rows = [];
  final List<_PhotoItem> _photos = [];
  late final ServicePhotoPicker _photoPicker =
      widget.photoPicker ?? ImagePickerServicePhotoPicker();
  late final ServicePhotoService _photoService =
      widget.photoService ?? ServicePhotoService();

  /// İlk kayıttan sonra (fotoğraf yüklemesi yarım kalsa da) tekrar kayıt
  /// güncelleme olur; mükerrer servis açılmaz.
  int? _savedVisitId;

  int? _customerId;
  String _chargeType = 'paid';
  ServiceVisit? _editing;
  ExchangeRateSnapshot? _usd;
  ExchangeRateSnapshot? _eur;
  bool _ratesLoading = false;
  bool _feeLoading = true;
  bool _saving = false;
  String? _savedSignature;
  bool _leaveApproved = false;

  bool get _isEdit => widget.visitId != null;
  int? get _visitId => widget.visitId ?? _savedVisitId;
  bool get _isPaid => _chargeType == 'paid';

  static double _parse(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;

  double? _rateFor(String currency) => switch (currency) {
    'TRY' => 1,
    'USD' => _usd?.rate,
    'EUR' => _eur?.rate,
    _ => null,
  };

  List<String> get _missingRates => {
    for (final row in _rows)
      if (_rateFor(row.currency) == null) row.currency,
  }.toList();

  ServicePricingV2 get _pricing => ServicePricingV2.compute(
    lines: [
      for (final row in _rows)
        if (_rateFor(row.currency) != null)
          (row.quantity, row.unitNetPrice * _rateFor(row.currency)!),
    ],
    laborBaseTry: _isPaid ? _parse(_laborCtrl) : 0,
    serviceDiscountRate: _isPaid ? _parse(_serviceDiscountCtrl) : 0,
    materialDiscountRate: _parse(_materialDiscountCtrl),
    vatRate: _editing?.vatRate ?? 20,
  );

  @override
  void initState() {
    super.initState();
    if (!_isEdit) _savedSignature = _signature();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    final customers = context.read<CustomerProvider>();
    final products = context.read<ProductProvider>();
    final visits = context.read<VisitProvider>();
    await Future.wait([
      if (customers.items.isEmpty) customers.load(),
      if (products.items.isEmpty) products.load(),
      if (_isEdit && visits.items.isEmpty) visits.load(),
    ]);
    if (!mounted) return;
    if (_isEdit) {
      final visit = visits.items
          .where((v) => v.id == widget.visitId)
          .firstOrNull;
      if (visit != null) _bind(visit);
      setState(() => _feeLoading = false);
      await _loadExistingPhotos(widget.visitId!);
    } else {
      await _loadStandardFee();
    }
    await _loadMissingRates();
  }

  Future<void> _loadExistingPhotos(int visitId) async {
    try {
      final photos = await _photoService.list(visitId);
      if (!mounted) return;
      setState(() => _photos.insertAll(0, photos.map(_PhotoItem.remote)));
      for (final item in _photos.where((p) => p.bytes == null)) {
        _photoService
            .content(visitId, item.remote!.id)
            .then((bytes) {
              if (mounted) setState(() => item.bytes = bytes);
            })
            .catchError((Object _) {});
      }
    } catch (_) {
      // Liste alınamazsa yeni fotoğraf eklemek yine mümkündür.
    }
  }

  Future<void> _loadStandardFee() async {
    final laborBefore = _laborCtrl.text;
    try {
      final fee = await _settingsService.getStandardFeeTry();
      if (!mounted) return;
      // Geciken yanıt, kullanıcı ücreti bu arada değiştirdiyse onu ezmez.
      if (_laborCtrl.text != laborBefore) return;
      // Yeni formun başlangıç değeri; kullanıcı değiştirmediyse imzaya dahil.
      final pristine = _signature() == _savedSignature;
      _laborCtrl.text = formatQuantityInput(fee);
      if (pristine) _savedSignature = _signature();
    } catch (_) {
      // Ayar okunamazsa alan boş kalır; kullanıcı bedeli girebilir.
    } finally {
      if (mounted) setState(() => _feeLoading = false);
    }
  }

  void _bind(ServiceVisit visit) {
    _editing = visit;
    _customerId = visit.customerId;
    _chargeType = visit.chargeType == 'paid' ? 'paid' : 'free';
    _techNotesCtrl.text = visit.technicianNotes ?? '';
    _customerNotesCtrl.text = visit.notes ?? '';
    _laborCtrl.text = formatQuantityInput(visit.laborAmountTry);
    _serviceDiscountCtrl.text = formatQuantityInput(visit.serviceDiscountRate);
    _materialDiscountCtrl.text = formatQuantityInput(
      visit.materialDiscountRate,
    );
    // Kayıttaki kurlar korunur; yeni kur yalnız eksik para birimi için alınır.
    if (visit.exchangeRate != null && visit.exchangeRate! > 0) {
      _usd = ExchangeRateSnapshot(
        baseCurrency: 'USD',
        quoteCurrency: 'TRY',
        rate: visit.exchangeRate!,
        rateDate: visit.exchangeRateDate ?? visit.createdAt,
        source: visit.exchangeRateSource ?? 'TCMB',
      );
    }
    if (visit.eurExchangeRate != null && visit.eurExchangeRate! > 0) {
      _eur = ExchangeRateSnapshot(
        baseCurrency: 'EUR',
        quoteCurrency: 'TRY',
        rate: visit.eurExchangeRate!,
        rateDate: visit.eurExchangeRateDate ?? visit.createdAt,
        source: visit.exchangeRateSource ?? 'TCMB',
      );
    }
    for (final row in _rows) {
      row.dispose();
    }
    _rows
      ..clear()
      ..addAll(
        visit.items.map(
          (item) => _MaterialRow(
            productId: item.productId,
            name: Product.cleanMaterialName(
              item.materialName,
              item.productCode,
            ),
            code: Product.cleanCode(item.productCode),
            currency: item.priceCurrency,
            unitListPrice: item.unitListPrice ?? item.unitPriceUsd,
            discountRate: item.discountRate,
            quantity: item.quantity,
          ),
        ),
      );
    _savedSignature = _signature();
  }

  /// Kurlar yalnız formdaki dövizli kalemler için gerekir; TL'de kur yok.
  Future<void> _loadMissingRates() async {
    final needUsd = _usd == null;
    final needEur = _eur == null;
    if (!needUsd && !needEur) return;
    setState(() => _ratesLoading = true);
    try {
      final results = await Future.wait([
        needUsd ? _safeRate(_rateService.getUsdTry) : Future.value(null),
        needEur ? _safeRate(_rateService.getEurTry) : Future.value(null),
      ]);
      if (!mounted) return;
      setState(() {
        _usd ??= results[0];
        _eur ??= results[1];
      });
    } finally {
      if (mounted) setState(() => _ratesLoading = false);
    }
  }

  Future<ExchangeRateSnapshot?> _safeRate(
    Future<ExchangeRateSnapshot> Function() load,
  ) async {
    try {
      return await load();
    } catch (_) {
      return null; // Uydurma kur yok; dövizli kalem kaydı engellenir.
    }
  }

  String _signature() => [
    _customerId,
    _chargeType,
    _techNotesCtrl.text,
    _customerNotesCtrl.text,
    _laborCtrl.text,
    _serviceDiscountCtrl.text,
    _materialDiscountCtrl.text,
    for (final row in _rows) ...[
      row.productId,
      row.name,
      row.currency,
      row.unitListPrice,
      row.qtyCtrl.text,
    ],
  ].join('\u0001');

  /// Yüklenmemiş fotoğraf veya sunucuya gitmemiş açıklama kaydedilmemiştir.
  bool get _photosDirty =>
      _photos.any((p) => p.needsUpload || p.captionChanged);

  bool get _hasUnsavedChanges =>
      !_leaveApproved &&
      (_photosDirty ||
          (_savedSignature != null && _signature() != _savedSignature));

  Future<bool> _confirmLeave() async {
    if (!_hasUnsavedChanges) return true;
    final leave = await showUnsavedChangesDialog(
      context,
      subject: 'Servis formunda',
      keyPrefix: 'service_form',
    );
    if (leave && mounted) {
      setState(() => _leaveApproved = true);
      return true;
    }
    return false;
  }

  Future<void> _addMaterial() async {
    final products = context.read<ProductProvider>();
    final selection = await showServiceMaterialPicker(
      context,
      products: products.items,
      onMarkServiceMaterial: (product) =>
          products.update(product.id, {'is_service_material': true}),
    );
    if (selection == null || !mounted) return;
    setState(() {
      final same = selection.product == null
          ? null
          : _rows
                .where((row) => row.productId == selection.product!.id)
                .firstOrNull;
      if (same != null) {
        // Aynı ürün ikinci kez eklenirse miktar artar; mükerrer satır olmaz.
        same.qtyCtrl.text = formatQuantityInput(same.quantity + 1);
      } else {
        _rows.add(
          _MaterialRow(
            productId: selection.product?.id,
            name: selection.name,
            code: selection.code,
            currency: selection.currency,
            unitListPrice: selection.unitListPrice,
            quantity: selection.quantity,
          ),
        );
      }
    });
  }

  void _changeQuantity(_MaterialRow row, double delta) {
    final next = row.quantity + delta;
    if (next <= 0) return;
    setState(() => row.qtyCtrl.text = formatQuantityInput(next));
  }

  void _removeRow(_MaterialRow row) {
    setState(() => _rows.remove(row));
    row.dispose();
  }

  Future<void> _editPrice(_MaterialRow row) async {
    final ctrl = TextEditingController(
      text: formatQuantityInput(row.unitListPrice),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(row.name),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText:
                'Birim fiyat (${row.currency == 'TRY' ? 'TL' : row.currency}, KDV hariç)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(
              dialogContext,
            ).pop(double.tryParse(ctrl.text.trim().replaceAll(',', '.'))),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (value == null || value < 0 || !mounted) return;
    setState(() => row.unitListPrice = value);
  }

  Future<void> _pickPhotos({required bool camera}) async {
    try {
      final picked = await _photoPicker.pick(camera: camera);
      if (!mounted || picked.isEmpty) return;
      setState(() {
        _photos.addAll(
          picked.map((p) => _PhotoItem.local(bytes: p.bytes, fileName: p.name)),
        );
      });
    } catch (error) {
      if (mounted) {
        _showError(
          camera
              ? 'Kamera açılamadı (izin verilmemiş olabilir)'
              : 'Galeri açılamadı',
        );
      }
    }
  }

  Future<void> _removePhoto(_PhotoItem item) async {
    final visitId = _visitId;
    if (item.remote != null && visitId != null) {
      final confirmed = await showDestructiveConfirmDialog(
        context,
        title: 'Fotoğrafı kaldır',
        message:
            'Fotoğraf servis kaydından kaldırılacak. Arşivdeki dosya silinmez.',
        confirmLabel: 'Kaldır',
      );
      if (!confirmed || !mounted) return;
      try {
        await _photoService.remove(visitId, item.remote!.id);
      } catch (error) {
        if (mounted) {
          _showError('Fotoğraf kaldırılamadı: ${parseApiError(error)}');
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() => _photos.remove(item));
    item.dispose();
  }

  /// Bekleyen/başarısız fotoğrafları sırayla yükler, değişen açıklamaları
  /// kaydeder. Başarısız sayısını döndürür.
  Future<int> _syncPhotos(int visitId) async {
    var failures = 0;
    for (final item in List<_PhotoItem>.of(_photos)) {
      if (!mounted) break;
      if (item.needsUpload && item.bytes != null) {
        setState(() {
          item.state = _PhotoState.uploading;
          item.error = null;
        });
        try {
          final saved = await _photoService.upload(
            visitId,
            clientUid: item.clientUid,
            bytes: item.bytes!,
            fileName: item.fileName,
            caption: item.captionCtrl.text,
          );
          if (!mounted) break;
          setState(() {
            item.remote = saved;
            item.state = _PhotoState.uploaded;
          });
        } catch (error) {
          failures++;
          if (!mounted) break;
          setState(() {
            item.state = _PhotoState.failed;
            item.error = parseApiError(error);
          });
          continue;
        }
        // Yanıt kaybolup aynı UID ile yeniden gönderildiyse sunucu ilk kaydı
        // (eski açıklama) döndürür; yükleme sürerken değişen açıklama da böyle
        // kalır. Fark burada yazılır, yoksa form "kaydedildi" diye kapanırdı.
        if (item.captionChanged && !await _saveCaption(visitId, item)) {
          failures++;
        }
      } else if (item.captionChanged) {
        if (!await _saveCaption(visitId, item)) failures++;
      }
    }
    return failures;
  }

  Future<bool> _saveCaption(int visitId, _PhotoItem item) async {
    try {
      final text = item.captionCtrl.text.trim();
      final saved = await _photoService.updateCaption(
        visitId,
        item.remote!.id,
        text.isEmpty ? null : text,
      );
      if (mounted) setState(() => item.remote = saved);
      return true;
    } catch (_) {
      return false;
    }
  }

  String? _percentError(String? text) {
    final value = double.tryParse((text ?? '').trim().replaceAll(',', '.'));
    if (value == null || value < 0 || value > 100) return '0–100 arası';
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_customerId == null) {
      _showError('Firma seçin');
      return;
    }
    if (_rows.any((row) => row.quantity <= 0)) {
      _showError('Malzeme miktarı sıfırdan büyük olmalı');
      return;
    }
    final missing = _missingRates;
    if (missing.isNotEmpty) {
      _showError(
        '${missing.join(', ')} kur alınamadı; dövizli malzeme kaydedilemez',
      );
      return;
    }
    setState(() => _saving = true);
    // Gönderilen içeriğin imzası: kayıt sürerken yapılan değişiklik bu imzada yoktur.
    final sentSignature = _signature();
    final data = <String, dynamic>{
      'customer_id': _customerId,
      if (_visitId == null) 'pricing_version': 2,
      'charge_type': _chargeType,
      'labor_amount_try': _isPaid ? _parse(_laborCtrl) : 0,
      'service_discount_rate': _isPaid ? _parse(_serviceDiscountCtrl) : 0,
      'material_discount_rate': _parse(_materialDiscountCtrl),
      'technician_notes': _techNotesCtrl.text.trim().isEmpty
          ? null
          : _techNotesCtrl.text.trim(),
      'notes': _customerNotesCtrl.text.trim().isEmpty
          ? null
          : _customerNotesCtrl.text.trim(),
      if (_usd != null) ...{
        'exchange_rate': _usd!.rate,
        'exchange_rate_date': _usd!.rateDate.toIso8601String(),
        'exchange_rate_source': _usd!.source,
      },
      if (_eur != null) ...{
        'eur_exchange_rate': _eur!.rate,
        'eur_exchange_rate_date': _eur!.rateDate.toIso8601String(),
      },
      'items': _rows.map((row) => row.toJson()).toList(),
    };
    final provider = context.read<VisitProvider>();
    int? visitId = _visitId;
    try {
      if (visitId != null) {
        await provider.update(visitId, data);
      } else {
        await provider.create(data);
        visitId = provider.lastSaved?.id;
        _savedVisitId = visitId;
      }
    } catch (error) {
      if (mounted) {
        _showError('Servis formu kaydedilemedi: ${parseApiError(error)}');
        setState(() => _saving = false);
      }
      return;
    }
    if (!mounted || visitId == null) return;
    final failures = await _syncPhotos(visitId);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _savedSignature = sentSignature;
    });
    if (failures > 0) {
      // Servis kaydedildi; formda kalınır, "Kaydet" yalnız eksikleri tamamlar.
      _showError(
        'Servis kaydedildi; $failures fotoğraf yüklenemedi. '
        'Bağlantıyı kontrol edip tekrar kaydedin.',
      );
      return;
    }
    if (_signature() != sentSignature || _photosDirty) {
      // Kayıt sürerken form/fotoğraf değişti: gönderilmeyen sürüm kaydedilmiş sayılmaz.
      _showError(
        'Kayıt sürerken yaptığınız değişiklikler henüz kaydedilmedi; '
        'tekrar kaydedin.',
      );
      return;
    }
    _leaveApproved = true;
    context.go('/visits/$visitId');
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(buildErrorSnackBar(message));
  }

  @override
  void dispose() {
    _techNotesCtrl.dispose();
    _customerNotesCtrl.dispose();
    _laborCtrl.dispose();
    _serviceDiscountCtrl.dispose();
    _materialDiscountCtrl.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    for (final photo in _photos) {
      photo.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !await _confirmLeave() || !context.mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          context.canPop() ? context.pop() : context.go('/visits');
        });
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final customers = context.watch<CustomerProvider>().items;
    final selectedCustomer = customers
        .where((c) => c.id == _customerId)
        .firstOrNull;
    final pricing = _pricing;
    final missing = _missingRates;
    final title = _isEdit ? 'Servis Formunu Düzenle' : 'Yeni Servis Formu';
    final editing = _editing;

    return Scaffold(
      appBar: AppOperationAppBar(
        title: title,
        parentTitle: 'Servisler',
        parentRoute: '/visits',
        confirmLeave: _confirmLeave,
      ),
      body: Form(
        key: _formKey,
        onChanged: () => setState(() {}),
        child: AppScrollableBody(
          maxWidth: 720,
          children: [
            if (editing != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${editing.serviceCode ?? ''} · '
                  '${DateFormat('dd.MM.yyyy HH:mm').format((editing.actualDate ?? editing.createdAt).toLocal())}'
                  '${(editing.technicianName ?? '').isEmpty ? '' : ' · ${editing.technicianName}'}',
                  key: const ValueKey('service_form_record_info'),
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
              ),
            AppSectionCard(
              icon: Icons.business_outlined,
              title: 'Firma',
              children: [
                CustomerSearchField(
                  customers: customers,
                  selected: selectedCustomer,
                  onSelected: (Customer c) =>
                      setState(() => _customerId = c.id),
                  onCreateNew: () async {
                    final customer = await showQuickCustomerDialog(context);
                    if (customer != null && mounted) {
                      setState(() => _customerId = customer.id);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppSectionCard(
              icon: Icons.home_repair_service_outlined,
              title: 'Kullanılan Servis Malzemeleri',
              children: [
                for (final row in _rows) _buildMaterialRow(row, pricing),
                if (missing.isNotEmpty)
                  Text(
                    _ratesLoading
                        ? 'Kur alınıyor…'
                        : '${missing.join(', ')}/TRY kuru alınamadı; bu '
                              'malzeme kaydedilemez.',
                    key: const ValueKey('service_form_rate_error'),
                    style: const TextStyle(color: AppTheme.danger),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('service_form_add_material'),
                    onPressed: _addMaterial,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Servis Malzemesi Ekle'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppSectionCard(
              icon: Icons.build_outlined,
              title: 'Yapılan İşlem / Teknisyen Notu',
              children: [
                TextFormField(
                  key: const ValueKey('service_form_tech_notes'),
                  controller: _techNotesCtrl,
                  minLines: 2,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: 'Yapılan işlem, değişen parça, ölçümler…',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppSectionCard(
              icon: Icons.chat_bubble_outline,
              title: 'Müşteri Notu',
              children: [
                TextFormField(
                  key: const ValueKey('service_form_customer_notes'),
                  controller: _customerNotesCtrl,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Müşterinin talebi veya notu',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppSectionCard(
              icon: Icons.photo_camera_outlined,
              title: 'Servis Fotoğrafları',
              description: 'Fotoğraflar servis kaydedilirken yüklenir.',
              children: [
                for (final photo in _photos) _buildPhotoTile(photo),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_photoPicker.supportsCamera)
                      OutlinedButton.icon(
                        key: const ValueKey('service_form_photo_camera'),
                        onPressed: _saving
                            ? null
                            : () => _pickPhotos(camera: true),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Fotoğraf Çek'),
                      ),
                    OutlinedButton.icon(
                      key: const ValueKey('service_form_photo_gallery'),
                      onPressed: _saving
                          ? null
                          : () => _pickPhotos(camera: false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galeriden Seç'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppSectionCard(
              icon: Icons.payments_outlined,
              title: 'Servis Ücreti',
              children: [
                SegmentedButton<String>(
                  key: const ValueKey('service_form_charge_type'),
                  segments: const [
                    ButtonSegment(value: 'paid', label: Text('Ücretli')),
                    ButtonSegment(value: 'free', label: Text('Ücretsiz')),
                  ],
                  selected: {_chargeType},
                  style: const ButtonStyle(
                    minimumSize: WidgetStatePropertyAll(Size(0, 48)),
                  ),
                  onSelectionChanged: (s) =>
                      setState(() => _chargeType = s.first),
                ),
                TextFormField(
                  key: const ValueKey('service_form_labor'),
                  controller: _isPaid ? _laborCtrl : null,
                  initialValue: _isPaid ? null : '0',
                  enabled: _isPaid,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Servis bedeli (TL, KDV hariç)',
                    helperText: _isPaid
                        ? (_feeLoading
                              ? 'Standart bedel yükleniyor…'
                              : 'Standart bedel ayarlardan gelir')
                        : 'Ücretsiz serviste işçilik alınmaz; malzeme ücretlidir',
                  ),
                  validator: (text) {
                    if (!_isPaid) return null;
                    final v = double.tryParse(
                      (text ?? '').trim().replaceAll(',', '.'),
                    );
                    return v == null || v < 0 ? 'Geçerli tutar girin' : null;
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppSectionCard(
              icon: Icons.percent,
              title: 'Servis İndirimi ve Malzeme İndirimi',
              children: [
                AdaptiveFieldRow(
                  maxColumns: 2,
                  minItemWidth: 160,
                  children: [
                    TextFormField(
                      key: const ValueKey('service_form_service_discount'),
                      controller: _serviceDiscountCtrl,
                      enabled: _isPaid,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Servis indirimi (%)',
                      ),
                      validator: (t) => _isPaid ? _percentError(t) : null,
                    ),
                    TextFormField(
                      key: const ValueKey('service_form_material_discount'),
                      controller: _materialDiscountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Malzeme indirimi (%)',
                      ),
                      validator: _percentError,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            _TotalCard(pricing: pricing),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('service_form_save'),
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Servis Formunu Kaydet'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoTile(_PhotoItem photo) {
    final (label, color) = switch (photo.state) {
      _PhotoState.pending => ('Kaydedilmedi', AppTheme.textMedium),
      _PhotoState.uploading => ('Yükleniyor…', AppTheme.textMedium),
      _PhotoState.uploaded => ('Yüklendi', Colors.green.shade700),
      _PhotoState.failed => ('Yüklenemedi', AppTheme.danger),
    };
    final bytes = photo.bytes;
    return Padding(
      key: ValueKey('service_form_photo_${photo.clientUid}'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 72,
              height: 72,
              child: bytes == null
                  ? const ColoredBox(
                      color: Color(0x11000000),
                      child: Icon(Icons.image_outlined),
                    )
                  : Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: photo.captionCtrl,
                  enabled: photo.state != _PhotoState.uploading,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    isDense: true,
                    counterText: '',
                    hintText: 'Açıklama (isteğe bağlı)',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (photo.state == _PhotoState.uploading)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    Flexible(
                      child: Text(
                        photo.error == null ? label : '$label: ${photo.error}',
                        key: ValueKey(
                          'service_form_photo_status_${photo.clientUid}',
                        ),
                        style: TextStyle(color: color, fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Fotoğrafı kaldır',
            onPressed: photo.state == _PhotoState.uploading || _saving
                ? null
                : () => _removePhoto(photo),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _buildMaterialRow(_MaterialRow row, ServicePricingV2 pricing) {
    final rate = _rateFor(row.currency);
    final unitTl = rate == null ? null : (row.unitNetPrice * rate).round();
    final priceText = row.unitListPrice > 0
        ? formatMaterialPrice(row.unitListPrice, row.currency)
        : 'Fiyat yok';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                InkWell(
                  key: const ValueKey('service_form_material_price'),
                  onTap: () => _editPrice(row),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: 1,
                      child: Text(
                        [
                          priceText,
                          if (row.currency != 'TRY' && unitTl != null)
                            '≈ ${formatCustomerTl(unitTl)}',
                        ].join(' · '),
                        style: TextStyle(
                          color: row.unitListPrice > 0
                              ? AppTheme.textMedium
                              : AppTheme.danger,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Azalt',
            onPressed: row.quantity > 1 ? () => _changeQuantity(row, -1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          SizedBox(
            width: 52,
            child: TextField(
              controller: row.qtyCtrl,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          IconButton(
            tooltip: 'Artır',
            onPressed: () => _changeQuantity(row, 1),
            icon: const Icon(Icons.add_circle_outline),
          ),
          IconButton(
            tooltip: 'Kaldır',
            onPressed: () => _removeRow(row),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  final ServicePricingV2 pricing;

  const _TotalCard({required this.pricing});

  @override
  Widget build(BuildContext context) {
    Widget line(String label, int amount, {bool negative = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            negative
                ? '-${formatCustomerTl(amount)}'
                : formatCustomerTl(amount),
          ),
        ],
      ),
    );

    return AppSectionCard(
      icon: Icons.receipt_long_outlined,
      title: 'Ödenecek Toplam',
      children: [
        line('Malzeme', pricing.materialSubtotalTl),
        if (pricing.materialDiscountTl > 0)
          line('Malzeme indirimi', pricing.materialDiscountTl, negative: true),
        line('Servis bedeli', pricing.laborBaseTl),
        if (pricing.laborDiscountTl > 0)
          line('Servis indirimi', pricing.laborDiscountTl, negative: true),
        const Divider(),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Ödenecek Toplam',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
            Text(
              formatCustomerTl(pricing.grandTotalTl),
              key: const ValueKey('service_form_grand_total'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
          ],
        ),
        const Text(
          'KDV dahil, en yakın 50 TL\'ye yuvarlanır. Kayıtta kesinleşir.',
          style: TextStyle(color: AppTheme.textMedium, fontSize: 12),
        ),
      ],
    );
  }
}
