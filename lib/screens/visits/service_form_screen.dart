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
import '../../models/service_request.dart';
import '../../models/visit.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/visit_provider.dart';
import '../../services/exchange_rate_service.dart';
import '../../services/service_chain_service.dart';
import '../../services/service_photo_service.dart';
import '../../services/service_settings_service.dart';
import '../../services/user_admin_service.dart';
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
///
/// Karar kaydı 2026-10-06: akış Firma → malzemeler → yapılan işlem → müşteri
/// notu → fotoğraflar → servis sonucu → (gerekirse) takip talebi → ücretli/
/// ücretsiz → indirimler → TL toplam → SERVİSİ KAPAT. Servis her zaman TL'dir;
/// katalog fiyatı kilitlidir, personel yalnız iskonto verir.
class ServiceFormScreen extends StatefulWidget {
  final int? visitId;

  /// Bir servis talebi (ör. takip talebi) için açılan form: müşteri talepten
  /// gelir, servis talebe bağlanır.
  final int? serviceRequestId;

  /// Testlerde sahte kamera/galeri ve fotoğraf servisi verilir.
  final ServicePhotoPicker? photoPicker;
  final ServicePhotoService? photoService;
  final UserAdminService? userService;
  final ServiceChainService? chainService;
  final ServiceSettingsService? settingsService;

  const ServiceFormScreen({
    super.key,
    this.visitId,
    this.serviceRequestId,
    this.photoPicker,
    this.photoService,
    this.userService,
    this.chainService,
    this.settingsService,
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

  /// "camera" = uygulamada çekildi, "gallery" = galeriden eklendi.
  final String? source;

  _PhotoItem.local({
    required this.bytes,
    required this.fileName,
    required this.source,
  }) : clientUid = ServicePhotoService.newClientUid(),
       captionCtrl = TextEditingController(),
       state = _PhotoState.pending;

  _PhotoItem.remote(ServicePhoto photo)
    : clientUid = photo.clientUid,
      fileName = photo.fileName,
      captionCtrl = TextEditingController(text: photo.caption ?? ''),
      state = _PhotoState.uploaded,
      remote = photo,
      source = photo.source;

  bool get needsUpload =>
      state == _PhotoState.pending || state == _PhotoState.failed;

  bool get captionChanged =>
      remote != null &&
      captionCtrl.text.trim() != (remote!.caption ?? '').trim();

  void dispose() => captionCtrl.dispose();
}

class _MaterialRow {
  final int? productId;
  String name;
  final String? code;
  String currency;
  double unitListPrice;
  double discountRate;
  String? unit;

  /// Katalog fiyatı kilitli: personel fiyatı değiştiremez, yalnız iskonto
  /// verir (sunucu da katalog fiyatını yazar). Katalogda fiyatı olmayan ürün
  /// ve katalog dışı kalem fiyatı girilebilir.
  final bool priceLocked;
  final TextEditingController qtyCtrl;

  _MaterialRow({
    required this.productId,
    required this.name,
    required this.code,
    required this.currency,
    required this.unitListPrice,
    this.discountRate = 0,
    this.unit,
    double quantity = 1,
  }) : priceLocked = productId != null && unitListPrice > 0,
       qtyCtrl = TextEditingController(text: formatQuantityInput(quantity));

  bool get isOffCatalog => productId == null;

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
    if ((unit ?? '').isNotEmpty) 'unit': unit,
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
  late final _settingsService =
      widget.settingsService ?? ServiceSettingsService();
  final List<_MaterialRow> _rows = [];
  final List<_PhotoItem> _photos = [];
  late final ServicePhotoPicker _photoPicker =
      widget.photoPicker ?? ImagePickerServicePhotoPicker();
  late final ServicePhotoService _photoService =
      widget.photoService ?? ServicePhotoService();
  late final UserAdminService _userService =
      widget.userService ?? UserAdminService();
  late final ServiceChainService _chain =
      widget.chainService ?? ServiceChainService();

  /// Servis sonucu (zorunlu) ve isteğe bağlı açıklaması.
  String? _serviceResult;
  final _resultNoteCtrl = TextEditingController();

  /// Parça / tekrar ziyaret: eski servise bağlı yeni talep (isteğe bağlı).
  bool _followUp = false;
  final _followReasonCtrl = TextEditingController();
  final _followPartsCtrl = TextEditingController();
  int? _followAssignee;
  bool _followAssigneeTouched = false;
  DateTime? _followDate;
  List<Technician>? _technicians;
  bool _techniciansFailed = false;

  /// Form bir talep için açıldıysa o talep (müşteri ve bağlantı).
  ServiceRequest? _linkedRequest;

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
  bool _feeLoadFailed = false;
  bool _feeManuallyEdited = false;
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
      await Future.wait([_loadStandardFee(), _loadLinkedRequest()]);
    }
    await _loadMissingRates();
  }

  Future<void> _loadLinkedRequest() async {
    final id = widget.serviceRequestId;
    if (id == null) return;
    try {
      final request = await _chain.request(id);
      if (!mounted) return;
      final pristine = _signature() == _savedSignature;
      setState(() {
        _linkedRequest = request;
        _customerId ??= request.customerId;
      });
      if (pristine) _savedSignature = _signature();
    } catch (_) {
      // Talep okunamazsa form bağımsız servis olarak açık kalır.
    }
  }

  Future<void> _loadTechnicians() async {
    if (_technicians != null) return;
    try {
      final list = await _userService.technicians();
      if (!mounted) return;
      final me = context.read<AuthProvider?>()?.user?.id;
      setState(() {
        _technicians = list;
        _techniciansFailed = false;
        // Varsayılan: servisi kapatan kişi; başka teknisyen seçilebilir.
        if (!_followAssigneeTouched && list.any((t) => t.id == me)) {
          _followAssignee = me;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _techniciansFailed = true);
    }
  }

  Future<void> _pickFollowDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followDate ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(
        () => _followDate = DateTime(picked.year, picked.month, picked.day, 9),
      );
    }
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
    if (mounted) {
      setState(() {
        _feeLoading = true;
        _feeLoadFailed = false;
      });
    }
    try {
      final fee = await _settingsService.getStandardFeeTry();
      if (!mounted) return;
      final userChangedDuringLoad = _laborCtrl.text != laborBefore;
      final pristine = _signature() == _savedSignature;
      if (!_feeManuallyEdited && !userChangedDuringLoad) {
        _laborCtrl.text = formatQuantityInput(fee);
      }
      if (pristine && !_feeManuallyEdited && !userChangedDuringLoad) {
        _savedSignature = _signature();
      }
      setState(() => _feeLoadFailed = false);
    } catch (_) {
      if (mounted) setState(() => _feeLoadFailed = true);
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
    _serviceResult = visit.serviceResult;
    _resultNoteCtrl.text = visit.resultNote ?? '';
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
            unit: item.unit,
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
    _serviceResult,
    _resultNoteCtrl.text,
    _followUp,
    _followReasonCtrl.text,
    _followPartsCtrl.text,
    _followAssignee,
    _followDate,
    for (final row in _rows) ...[
      row.productId,
      row.name,
      row.currency,
      row.unitListPrice,
      row.discountRate,
      row.unit,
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
            discountRate: selection.discountRate,
            unit: selection.unit,
            quantity: selection.quantity,
          ),
        );
      }
    });
  }

  /// Katalog dışı kalem her alanıyla düzenlenir (ad, miktar, birim, fiyat,
  /// para birimi, iskonto).
  Future<void> _editOffCatalog(_MaterialRow row) async {
    final edited = await showOffCatalogMaterialDialog(
      context,
      initial: ServiceMaterialSelection(
        product: null,
        name: row.name,
        code: null,
        currency: row.currency,
        unitListPrice: row.unitListPrice,
        quantity: row.quantity,
        unit: row.unit,
        discountRate: row.discountRate,
      ),
    );
    if (edited == null || !mounted) return;
    setState(() {
      row
        ..name = edited.name
        ..currency = edited.currency
        ..unitListPrice = edited.unitListPrice
        ..discountRate = edited.discountRate
        ..unit = edited.unit;
      row.qtyCtrl.text = formatQuantityInput(edited.quantity);
    });
    await _loadMissingRatesFor(edited.currency);
  }

  /// Katalog dışı kalem yeni bir döviz seçtiyse o kur alınır.
  Future<void> _loadMissingRatesFor(String currency) async {
    if (_rateFor(currency) == null) await _loadMissingRates();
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
          picked.map(
            (p) => _PhotoItem.local(
              bytes: p.bytes,
              fileName: p.name,
              source: camera ? 'camera' : 'gallery',
            ),
          ),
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
            source: item.source,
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

  bool get _followUpAllowed =>
      _visitId == null && ServiceVisit.followUpResults.contains(_serviceResult);

  Future<void> _submit({bool asNew = false}) async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_customerId == null) {
      _showError('Firma seçin');
      return;
    }
    if (_serviceResult == null) {
      _showError('Servis sonucunu seçin');
      return;
    }
    if (_rows.any((row) => row.quantity <= 0)) {
      _showError('Malzeme miktarı sıfırdan büyük olmalı');
      return;
    }
    if (asNew && _photosDirty) {
      _showError(
        'Fotoğraflar kopyalanmaz. Farklı kaydetmek için bekleyen fotoğraf '
        'değişikliklerini geri alın.',
      );
      return;
    }
    // Yeni raporda yalnızca kullanılan dövizlerin güncel kuru gerekir.
    // Kaynak servis için formdaki kayıtlı kurları değiştirmeyin.
    final currencies = _rows.map((row) => row.currency).toSet();
    var usd = _usd;
    var eur = _eur;
    if (asNew) {
      setState(() => _saving = true);
      final rates = await Future.wait([
        currencies.contains('USD')
            ? _safeRate(_rateService.getUsdTry)
            : Future.value(null),
        currencies.contains('EUR')
            ? _safeRate(_rateService.getEurTry)
            : Future.value(null),
      ]);
      if (!mounted) return;
      usd = rates[0];
      eur = rates[1];
    }
    final missing = currencies.difference({
      'TRY',
      if (usd != null) 'USD',
      if (eur != null) 'EUR',
    });
    if (missing.isNotEmpty) {
      if (asNew) setState(() => _saving = false);
      _showError(
        '${missing.join(', ')} kur alınamadı; dövizli malzeme kaydedilemez',
      );
      return;
    }
    if (!asNew) setState(() => _saving = true);
    // Gönderilen içeriğin imzası: kayıt sürerken yapılan değişiklik bu imzada yoktur.
    final sentSignature = _signature();
    final data = <String, dynamic>{
      'customer_id': _customerId,
      if (asNew || _visitId == null) 'pricing_version': 2,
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
      'service_result': _serviceResult,
      'result_note': _resultNoteCtrl.text.trim().isEmpty
          ? null
          : _resultNoteCtrl.text.trim(),
      if (!asNew && _visitId == null && _linkedRequest != null)
        'service_request_id': _linkedRequest!.id,
      // Takip talebi servisle aynı kayıtta açılır; tekrar kayıt (güncelleme)
      // ikinci talep açmaz.
      if (!asNew && _followUpAllowed && _followUp)
        'follow_up': ServiceChainService.followUpBody(
          reason: _followReasonCtrl.text,
          neededParts: _followPartsCtrl.text,
          assignedUserId: _followAssignee,
          scheduledDate: _followDate,
        ),
      if (usd != null) ...{
        'exchange_rate': usd.rate,
        'exchange_rate_date': usd.rateDate.toIso8601String(),
        'exchange_rate_source': usd.source,
      },
      if (eur != null) ...{
        'eur_exchange_rate': eur.rate,
        'eur_exchange_rate_date': eur.rateDate.toIso8601String(),
      },
      'items': _rows.map((row) => row.toJson()).toList(),
    };
    final provider = context.read<VisitProvider>();
    int? visitId = asNew ? null : _visitId;
    try {
      if (visitId != null) {
        await provider.update(visitId, data);
      } else {
        await provider.create(data);
        visitId = provider.lastSaved?.id;
        if (!asNew) _savedVisitId = visitId;
      }
    } catch (error) {
      if (mounted) {
        _showError('Servis formu kaydedilemedi: ${parseApiError(error)}');
        setState(() => _saving = false);
      }
      return;
    }
    if (!mounted || visitId == null) return;
    if (asNew) {
      // Eski fotoğraflar ve açıklamaları yalnızca kaynak servise aittir.
      _leaveApproved = true;
      context.go('/visits/$visitId');
      return;
    }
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
    _resultNoteCtrl.dispose();
    _followReasonCtrl.dispose();
    _followPartsCtrl.dispose();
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
            if (_linkedRequest != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Talep: ${_linkedRequest!.title}',
                  key: const ValueKey('service_form_linked_request'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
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
            _buildResultSection(),
            if (_followUpAllowed) ...[
              const SizedBox(height: 12),
              _buildFollowUpSection(),
            ],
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
                              : _feeLoadFailed
                              ? 'Standart bedel ayarlardan yüklenemedi. Elle girebilir veya yeniden deneyebilirsiniz.'
                              : _isEdit
                              ? 'Kayıttaki servis bedeli'
                              : _feeManuallyEdited
                              ? 'Girdiğiniz servis bedeli korunuyor.'
                              : 'Standart bedel ayarlardan yüklendi.')
                        : 'Ücretsiz serviste işçilik alınmaz; malzeme ücretlidir',
                  ),
                  onChanged: _isPaid
                      ? (_) {
                          if (!_feeManuallyEdited) {
                            setState(() => _feeManuallyEdited = true);
                          }
                        }
                      : null,
                  validator: (text) {
                    if (!_isPaid) return null;
                    final v = double.tryParse(
                      (text ?? '').trim().replaceAll(',', '.'),
                    );
                    return v == null || v < 0 ? 'Geçerli tutar girin' : null;
                  },
                ),
                if (_isPaid && _feeLoadFailed)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      key: const ValueKey('service_form_fee_retry'),
                      onPressed: _feeLoading ? null : _loadStandardFee,
                      icon: const Icon(Icons.refresh),
                      label: Text(_feeLoading ? 'Yükleniyor…' : 'Yeniden dene'),
                    ),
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
            if (_isEdit) ...[
              OutlinedButton.icon(
                key: const ValueKey('service_form_save_as_new'),
                onPressed: _saving ? null : () => _submit(asNew: true),
                icon: const Icon(Icons.copy_outlined),
                label: const Text('Farklı Kaydet'),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              key: const ValueKey('service_form_save'),
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _isEdit ? Icons.save_outlined : Icons.task_alt_outlined,
                    ),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              label: Text(_isEdit ? 'Değişiklikleri Kaydet' : 'SERVİSİ KAPAT'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildResultSection() {
    return AppSectionCard(
      key: const ValueKey('service_form_result_section'),
      icon: Icons.flag_outlined,
      title: 'Servis Sonucu',
      description: 'Her servis kapanır; sonucu seçin.',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(:key, :value)
                in ServiceVisit.serviceResultLabels.entries)
              ChoiceChip(
                key: ValueKey('service_form_result_$key'),
                label: Text(value),
                selected: _serviceResult == key,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: _saving
                    ? null
                    : (_) => setState(() => _serviceResult = key),
              ),
          ],
        ),
        if (_serviceResult != null)
          TextFormField(
            key: const ValueKey('service_form_result_note'),
            controller: _resultNoteCtrl,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: _serviceResult == 'other'
                  ? 'Açıklama (zorunlu)'
                  : 'Sonuç notu (isteğe bağlı)',
            ),
            validator: (text) =>
                _serviceResult == 'other' && (text ?? '').trim().isEmpty
                ? 'Açıklama yazın'
                : null,
          ),
      ],
    );
  }

  Widget _buildFollowUpSection() {
    final technicians = _technicians ?? const <Technician>[];
    return AppSectionCard(
      key: const ValueKey('service_form_follow_up_section'),
      icon: Icons.event_repeat_outlined,
      title: 'Takip Talebi',
      description:
          'İsteğe bağlı. Bu servis kapanır; yeni talep bu servise bağlanır.',
      children: [
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            key: const ValueKey('service_form_follow_up_toggle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Yeni servis talebi aç'),
            value: _followUp,
            onChanged: _saving
                ? null
                : (on) {
                    setState(() => _followUp = on);
                    if (on) _loadTechnicians();
                  },
          ),
        ),
        if (_followUp) ...[
          TextFormField(
            key: const ValueKey('service_form_follow_up_reason'),
            controller: _followReasonCtrl,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Neden tekrar gidiliyor?',
            ),
          ),
          TextFormField(
            key: const ValueKey('service_form_follow_up_parts'),
            controller: _followPartsCtrl,
            decoration: InputDecoration(
              labelText: _serviceResult == 'parts_needed'
                  ? 'Gereken parça'
                  : 'Gereken parça (varsa)',
            ),
          ),
          const SizedBox(height: 8),
          InputDecorator(
            decoration: InputDecoration(
              labelText: 'Atanacak teknisyen',
              helperText: _techniciansFailed
                  ? 'Teknisyen listesi alınamadı; talep atanmadan açılır.'
                  : null,
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int?>(
                key: const ValueKey('service_form_follow_up_technician'),
                value: technicians.any((t) => t.id == _followAssignee)
                    ? _followAssignee
                    : null,
                isExpanded: true,
                isDense: true,
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Atanmadı'),
                  ),
                  for (final t in technicians)
                    DropdownMenuItem<int?>(
                      value: t.id,
                      child: Text(t.fullName),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _followAssignee = value;
                  _followAssigneeTouched = true;
                }),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('service_form_follow_up_date'),
              onPressed: _pickFollowDate,
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              icon: const Icon(Icons.event_outlined),
              label: Text(
                _followDate == null
                    ? 'Planlanan tarih (isteğe bağlı)'
                    : DateFormat('dd.MM.yyyy', 'tr_TR').format(_followDate!),
              ),
            ),
          ),
        ],
      ],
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
                        [
                          photo.error == null
                              ? label
                              : '$label: ${photo.error}',
                          ?ServicePhoto.sourceLabel(photo.source),
                        ].join(' · '),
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

  /// Satır notu: "20 USD → 985 TL" (servis her zaman TL; kur kayıtta
  /// snapshot olur), varsa birim ve iskonto.
  String _priceNote(_MaterialRow row) {
    if (row.unitListPrice <= 0) return 'Fiyat yok — fiyat girin';
    final unit = (row.unit ?? '').isEmpty ? '' : ' / ${row.unit}';
    final base = '${formatMaterialPrice(row.unitListPrice, row.currency)}$unit';
    final rate = _rateFor(row.currency);
    final converted = row.currency == 'TRY' || rate == null
        ? base
        : '$base → ${formatCustomerTl((row.unitListPrice * rate).round())}';
    return row.discountRate > 0
        ? '$converted · %${formatQuantityInput(row.discountRate)} iskonto'
        : converted;
  }

  Widget _buildMaterialRow(_MaterialRow row, ServicePricingV2 pricing) {
    final note = Text(
      _priceNote(row),
      style: TextStyle(
        color: row.unitListPrice > 0 ? AppTheme.textMedium : AppTheme.danger,
        fontSize: 13,
      ),
    );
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
                if (row.priceLocked)
                  // Katalog fiyatı: değiştirilemez, yalnız iskonto verilir.
                  Row(
                    key: const ValueKey('service_form_material_price'),
                    children: [
                      Flexible(child: note),
                      const SizedBox(width: 4),
                      const Tooltip(
                        message: 'Katalog fiyatı (değiştirilemez)',
                        child: Icon(
                          Icons.lock_outline,
                          size: 14,
                          color: AppTheme.textLight,
                        ),
                      ),
                    ],
                  )
                else
                  InkWell(
                    key: const ValueKey('service_form_material_price'),
                    onTap: () => row.isOffCatalog
                        ? _editOffCatalog(row)
                        : _editPrice(row),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1,
                        child: note,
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
