import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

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
import '../../widgets/products/quick_product_create_dialog.dart';
import '../quotes/widgets/customer_picker.dart';
import '../quotes/widgets/product_search_field.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';
import '../widgets/exchange_rate_strip.dart';
import '../widgets/unsaved_changes_dialog.dart';

class VisitFormScreen extends StatefulWidget {
  final int? visitId;

  const VisitFormScreen({super.key, this.visitId});

  @override
  State<VisitFormScreen> createState() => _VisitFormScreenState();
}

class _VisitFormScreenState extends State<VisitFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _complaintCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _techNotesCtrl = TextEditingController();
  final _technicianCtrl = TextEditingController();
  final _laborCtrl = TextEditingController(text: '0');
  final _vatCtrl = TextEditingController(text: '20');
  final List<_MaterialRow> _items = [];
  final _exchangeRateService = ExchangeRateService();

  int? _customerId;
  DateTime? _scheduledDate;
  DateTime? _actualDate;
  String _status = 'scheduled';
  String _chargeType = 'paid';
  bool _saving = false;
  bool _rateLoading = false;
  String? _rateError;
  ExchangeRateSnapshot? _exchangeRate;
  String? _savedSignature;
  bool _leaveApproved = false;
  final _fmt = NumberFormat('#,##0.00', 'tr_TR');
  double get _activeRate => _exchangeRate?.rate ?? 0;

  bool get _isEdit => widget.visitId != null;

  double get _materialTotalUsd =>
      _items.fold(0, (sum, item) => sum + item.totalPriceUsd);
  double get _laborAmountUsd =>
      double.tryParse(_laborCtrl.text.replaceAll(',', '.')) ?? 0;
  double get _vatRate =>
      double.tryParse(_vatCtrl.text.replaceAll(',', '.')) ?? 20;
  double get _vatTotalUsd =>
      (_materialTotalUsd + _laborAmountUsd) * _vatRate / 100;
  double get _grandTotalUsd =>
      _materialTotalUsd + _laborAmountUsd + _vatTotalUsd;
  double get _materialTotalTry => _materialTotalUsd * _activeRate;
  double get _laborAmountTry => _laborAmountUsd * _activeRate;
  double get _vatTotalTry => _vatTotalUsd * _activeRate;
  double get _grandTotalTry => _grandTotalUsd * _activeRate;

  @override
  void initState() {
    super.initState();
    if (!_isEdit) {
      // Servis çoğunlukla aynı gün girilir; tarih gerekirse değiştirilir.
      _scheduledDate = DateTime.now();
      _items.add(_MaterialRow.empty());
      _savedSignature = _signature();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final customerProvider = context.read<CustomerProvider>();
      final productProvider = context.read<ProductProvider>();
      if (customerProvider.items.isEmpty) {
        await customerProvider.load();
      }
      if (productProvider.items.isEmpty) {
        await productProvider.load();
      }
      if (!mounted) return;

      if (_isEdit) {
        final visitProvider = context.read<VisitProvider>();
        if (visitProvider.items.isEmpty) {
          await visitProvider.load();
        }
        if (!mounted) return;

        final visit = visitProvider.items
            .where((item) => item.id == widget.visitId)
            .firstOrNull;
        if (visit != null) {
          _bindVisit(visit, productProvider.items);
          if (!visit.hasExchangeRate) {
            await _loadExchangeRate();
          }
        } else {
          await _loadExchangeRate();
        }
      } else {
        await _loadExchangeRate();
      }
    });
  }

  void _bindVisit(ServiceVisit visit, List<Product> products) {
    setState(() {
      _customerId = visit.customerId;
      _scheduledDate = visit.scheduledDate;
      _actualDate = visit.actualDate;
      _status = visit.status;
      _chargeType = visit.chargeType;
      _complaintCtrl.text = visit.complaint ?? '';
      _notesCtrl.text = visit.notes ?? '';
      _techNotesCtrl.text = visit.technicianNotes ?? '';
      _technicianCtrl.text = visit.technicianName ?? '';
      _laborCtrl.text = formatQuantityInput(visit.laborAmountUsd);
      _vatCtrl.text = formatQuantityInput(visit.vatRate);
      if (visit.hasExchangeRate) {
        _exchangeRate = ExchangeRateSnapshot(
          baseCurrency: visit.baseCurrency,
          quoteCurrency: visit.displayCurrency,
          rate: visit.exchangeRate!,
          rateDate: visit.exchangeRateDate ?? visit.scheduledDate,
          source: visit.exchangeRateSource ?? 'TCMB',
        );
      }
      _items
        ..clear()
        ..addAll(
          visit.items.map(
            (item) => _MaterialRow(
              codeCtrl: TextEditingController(
                text: Product.cleanCode(item.productCode),
              ),
              nameCtrl: TextEditingController(
                text: Product.cleanMaterialName(
                  item.materialName,
                  item.productCode,
                ),
              ),
              qtyCtrl: TextEditingController(
                text: formatQuantityInput(item.quantity),
              ),
              priceCtrl: TextEditingController(
                text: formatQuantityInput(item.unitPriceUsd),
              ),
              // Eski kayıtlar SKU, yeniler temiz model kodu taşır.
              selectedProductId: products
                  .where(
                    (product) =>
                        (item.productCode ?? '').isNotEmpty &&
                        (product.sku == item.productCode ||
                            product.presentationCode == item.productCode),
                  )
                  .firstOrNull
                  ?.id,
            ),
          ),
        );
      if (_items.isEmpty) {
        _items.add(_MaterialRow.empty());
      }
    });
    _savedSignature = _signature();
  }

  /// Kullanıcının değiştirebildiği her şeyin özeti (kur hariç).
  String _signature() => [
    _customerId,
    _scheduledDate?.toIso8601String(),
    _actualDate?.toIso8601String(),
    _status,
    _chargeType,
    _complaintCtrl.text,
    _notesCtrl.text,
    _techNotesCtrl.text,
    _technicianCtrl.text,
    _laborCtrl.text,
    _vatCtrl.text,
    for (final row in _items) ...[
      row.selectedProductId,
      row.codeCtrl.text,
      row.nameCtrl.text,
      row.qtyCtrl.text,
      row.priceCtrl.text,
    ],
  ].join('\u0001');

  bool get _hasUnsavedChanges =>
      !_leaveApproved &&
      _savedSignature != null &&
      _signature() != _savedSignature;

  /// Yalnız gerçekten kaydedilmemiş değişiklik varsa sorar.
  Future<bool> _confirmLeave() async {
    if (!_hasUnsavedChanges) return true;
    final leave = await showUnsavedChangesDialog(
      context,
      subject: 'Servis formunda',
      keyPrefix: 'visit',
    );
    if (leave && mounted) {
      setState(() => _leaveApproved = true);
      return true;
    }
    return false;
  }

  void _selectCustomer(Customer customer) {
    setState(() => _customerId = customer.id);
  }

  Future<void> _createCustomer() async {
    final customer = await showQuickCustomerDialog(context);
    if (customer == null || !mounted) return;
    _selectCustomer(customer);
  }

  /// Formdan çıkmadan yeni ürün: boş satır varsa ona, yoksa yeni satıra.
  Future<void> _openQuickProductDialog() async {
    final product = await showQuickProductCreateDialog(context);
    if (product == null || !mounted) return;
    final empty = _items
        .where(
          (row) =>
              row.selectedProductId == null &&
              row.materialName.isEmpty &&
              row.priceCtrl.text.trim().isEmpty,
        )
        .firstOrNull;
    final target = empty ?? _MaterialRow.empty();
    if (empty == null) _items.add(target);
    _applyProductToRow(target, product);
  }

  Future<void> _loadExchangeRate() async {
    setState(() {
      _rateLoading = true;
      _rateError = null;
    });

    try {
      final rate = await _exchangeRateService.getUsdTry();
      if (!mounted) return;
      setState(() {
        _exchangeRate = rate;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _rateError =
            'TCMB kuru alınamadı. Bağlantıyı kontrol edip tekrar deneyin.';
      });
    } finally {
      if (mounted) {
        setState(() => _rateLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _complaintCtrl.dispose();
    _notesCtrl.dispose();
    _techNotesCtrl.dispose();
    _technicianCtrl.dispose();
    _laborCtrl.dispose();
    _vatCtrl.dispose();
    for (final row in _items) {
      row.dispose();
    }
    super.dispose();
  }

  Future<DateTime?> _pickDateTime(DateTime? initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 3650)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (date == null || !mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial ?? DateTime.now()),
    );
    if (time == null) return null;

    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _selectScheduledDate() async {
    final picked = await _pickDateTime(_scheduledDate);
    if (picked != null) {
      setState(() => _scheduledDate = picked);
    }
  }

  Future<void> _selectActualDate() async {
    final picked = await _pickDateTime(_actualDate ?? _scheduledDate);
    if (picked != null) {
      setState(() => _actualDate = picked);
    }
  }

  void _addItem() {
    setState(() => _items.add(_MaterialRow.empty()));
  }

  Future<void> _removeItem(int index) async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Servis Kalemini Sil',
      message:
          'Bu servis kalemini formdan kaldırmak istediğinizden emin misiniz?',
    );
    if (!confirmed || !mounted) {
      return;
    }
    final row = _items.removeAt(index);
    row.dispose();
    setState(() {});
  }

  String _formatProductNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _applyProductToRow(_MaterialRow row, Product? product) {
    setState(() {
      row.selectedProductId = product?.id;
      if (product == null) return;
      // TP-019E: satıra dahili SKU değil temiz model kodu ve kısa ad yazılır.
      row.codeCtrl.text = Product.cleanCode(product.presentationCode);
      row.nameCtrl.text = product.shortLabel;
      row.priceCtrl.text = _formatProductNumber(product.servicePriceUsd);
    });
  }

  Future<void> _submit({bool asNew = false}) async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_exchangeRate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        buildErrorSnackBar('Servis formu için TCMB USD/TRY kuru gerekli'),
      );
      return;
    }
    if (_scheduledDate == null || _customerId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(buildErrorSnackBar('Firma ve planlanan tarih zorunludur'));
      return;
    }

    setState(() => _saving = true);
    final data = {
      'customer_id': _customerId,
      'scheduled_date': _scheduledDate!.toIso8601String(),
      if (!asNew && _actualDate != null)
        'actual_date': _actualDate!.toIso8601String(),
      'status': asNew ? 'scheduled' : _status,
      'charge_type': _chargeType,
      'complaint': _complaintCtrl.text.trim().isEmpty
          ? null
          : _complaintCtrl.text.trim(),
      'technician_name': _technicianCtrl.text.trim().isEmpty
          ? null
          : _technicianCtrl.text.trim(),
      'notes': _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      'technician_notes': _techNotesCtrl.text.trim().isEmpty
          ? null
          : _techNotesCtrl.text.trim(),
      'exchange_rate': _exchangeRate!.rate,
      'exchange_rate_date': _exchangeRate!.rateDate.toIso8601String(),
      'exchange_rate_source': _exchangeRate!.source,
      'labor_amount_usd': _laborAmountUsd,
      'vat_rate': _vatRate,
      'items': _items
          .map(
            (row) => {
              if (row.productCode.isNotEmpty) 'product_code': row.productCode,
              'material_name': row.materialName,
              'quantity': row.quantity,
              'unit_price_usd': row.unitPriceUsd,
            },
          )
          .toList(),
    };

    try {
      final provider = context.read<VisitProvider>();
      if (_isEdit && !asNew) {
        await provider.update(widget.visitId!, data);
      } else {
        await provider.create(data);
      }

      if (mounted) {
        _leaveApproved = true;
        // Kayıt → servis detayı (PDF ve durum bir adım ötede).
        final savedId =
            provider.lastSaved?.id ?? (asNew ? null : widget.visitId);
        context.go(savedId == null ? '/visits' : '/visits/$savedId');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(buildErrorSnackBar('Servis formu kaydedilemedi'));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Geri tuşu / sistem geri: kaydedilmemiş değişiklik varsa önce sor.
    return PopScope(
      // canPop yalnız rebuild'de okunur; metin alanları rebuild tetiklemez.
      // Karar her zaman çıkış anında (_confirmLeave) verilir.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !await _confirmLeave() || !context.mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          context.canPop() ? context.pop() : context.go('/visits');
        });
      },
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final customerProvider = context.watch<CustomerProvider>();
    final productProvider = context.watch<ProductProvider>();
    final customers = customerProvider.items;
    final products = productProvider.items
        .where((item) => item.isActive)
        .toList();
    final dateFormatter = DateFormat('dd.MM.yyyy HH:mm');
    final title = _isEdit ? 'Servis Formunu Düzenle' : 'Yeni Servis Formu';

    if (customerProvider.loading && customers.isEmpty) {
      return Scaffold(
        appBar: AppOperationAppBar(
          title: title,
          parentTitle: 'Servisler',
          parentRoute: '/visits',
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final selectedCustomer = customers
        .where((customer) => customer.id == _customerId)
        .firstOrNull;

    return Scaffold(
      appBar: AppOperationAppBar(
        title: title,
        parentTitle: 'Servisler',
        parentRoute: '/visits',
        confirmLeave: _confirmLeave,
      ),
      body: Form(
        key: _formKey,
        child: AppScrollableBody(
          maxWidth: 1080,
          children: [
            ExchangeRateStrip(
              key: const ValueKey('visit_rate_strip'),
              usd: _exchangeRate,
              loading: _rateLoading,
              error: _rateError,
              onRefresh: _loadExchangeRate,
              lockNote: 'Kaydedilen servise sabitlenir.',
            ),
            const SizedBox(height: 16),
            AppSectionCard(
              icon: Icons.event_note_outlined,
              title: 'Servis Bilgileri',
              children: [
                AdaptiveFieldRow(
                  maxColumns: 3,
                  minItemWidth: 220,
                  children: [
                    FormField<int>(
                      validator: (_) =>
                          _customerId == null ? 'Firma seçin' : null,
                      builder: (field) => CustomerSearchField(
                        customers: customers,
                        selected: selectedCustomer,
                        errorText: field.errorText,
                        onSelected: _selectCustomer,
                        onCreateNew: _createCustomer,
                      ),
                    ),
                    AppDatePickerField(
                      label: 'Planlanan Tarih',
                      icon: Icons.schedule_outlined,
                      value: _scheduledDate == null
                          ? null
                          : dateFormatter.format(_scheduledDate!),
                      onTap: _selectScheduledDate,
                      placeholder: 'Tarih seçin',
                      hasError: _scheduledDate == null,
                    ),
                    AppDatePickerField(
                      label: 'Gerçekleşen Tarih',
                      icon: Icons.access_time_outlined,
                      value: _actualDate == null
                          ? null
                          : dateFormatter.format(_actualDate!),
                      onTap: _selectActualDate,
                      placeholder: 'Opsiyonel',
                    ),
                  ],
                ),
                AdaptiveFieldRow(
                  maxColumns: 3,
                  minItemWidth: 220,
                  children: [
                    DropdownButtonFormField<String>(
                      key: ValueKey(_status),
                      initialValue: _status,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Durum',
                        prefixIcon: Icon(Icons.flag_outlined),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'scheduled',
                          child: Text('Planlandı'),
                        ),
                        DropdownMenuItem(
                          value: 'in_progress',
                          child: Text('Devam Ediyor'),
                        ),
                        DropdownMenuItem(
                          value: 'completed',
                          child: Text('Tamamlandı'),
                        ),
                        DropdownMenuItem(
                          value: 'cancelled',
                          child: Text('İptal'),
                        ),
                      ],
                      onChanged: (value) => setState(() => _status = value!),
                    ),
                    DropdownButtonFormField<String>(
                      key: ValueKey(_chargeType),
                      initialValue: _chargeType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Ücret durumu',
                      ),
                      items: ServiceVisit.chargeTypeLabels.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _chargeType = value!),
                    ),
                    TextFormField(
                      controller: _technicianCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Teknik Personel',
                        prefixIcon: Icon(Icons.engineering_outlined),
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _complaintCtrl,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Şikayet / Talep',
                    alignLabelWithHint: true,
                    prefixIcon: Icon(Icons.report_problem_outlined),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppSectionCard(
              icon: Icons.inventory_2_outlined,
              title: 'Malzeme ve Hizmet',
              trailing: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton.icon(
                    key: const ValueKey('visit_new_product'),
                    onPressed: _openQuickProductDialog,
                    icon: const Icon(Icons.add_box_outlined, size: 18),
                    label: const Text('Yeni Ürün'),
                  ),
                  TextButton.icon(
                    onPressed: _addItem,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Kalem Ekle'),
                  ),
                ],
              ),
              children: [
                for (final entry in _items.asMap().entries)
                  _MaterialCard(
                    key: ObjectKey(entry.value),
                    row: entry.value,
                    products: products,
                    canDelete: _items.length > 1,
                    fmt: _fmt,
                    exchangeRate: _activeRate,
                    onDelete: () => _removeItem(entry.key),
                    onChanged: () => setState(() {}),
                    onProductSelected: (productId) => _applyProductToRow(
                      entry.value,
                      products
                          .where((item) => item.id == productId)
                          .firstOrNull,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            AppSectionCard(
              icon: Icons.notes_outlined,
              title: 'Yapılan İşlem ve Notlar',
              children: [
                TextFormField(
                  controller: _techNotesCtrl,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Yapılan İşlem / Teknisyen Notu',
                    alignLabelWithHint: true,
                    prefixIcon: Icon(Icons.fact_check_outlined),
                  ),
                ),
                TextFormField(
                  controller: _notesCtrl,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Müşteri Notu',
                    alignLabelWithHint: true,
                    prefixIcon: Icon(Icons.edit_note_outlined),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppSectionCard(
              icon: Icons.calculate_outlined,
              title: 'Servis Bedeli',
              children: [
                AdaptiveFieldRow(
                  maxColumns: 2,
                  minItemWidth: 220,
                  children: [
                    TextFormField(
                      controller: _laborCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'İşçilik (USD)',
                        prefixIcon: Icon(Icons.handyman_outlined),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    TextFormField(
                      controller: _vatCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'KDV Oranı (%)',
                        prefixIcon: Icon(Icons.percent_outlined),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
                _VisitSummaryCard(
                  exchangeRate: _activeRate,
                  items: [
                    for (final row in _items)
                      ServiceVisitItem(
                        materialName: row.materialName,
                        quantity: row.quantity,
                        unitPriceUsd: row.unitPriceUsd,
                        unitPrice: 0,
                        totalPriceUsd: row.totalPriceUsd,
                        totalPrice: 0,
                      ),
                  ],
                  vatRate: _vatRate,
                  materialTotalUsd: _materialTotalUsd,
                  laborAmountUsd: _laborAmountUsd,
                  vatTotalUsd: _vatTotalUsd,
                  grandTotalUsd: _grandTotalUsd,
                  materialTotalTry: _materialTotalTry,
                  laborAmountTry: _laborAmountTry,
                  vatTotalTry: _vatTotalTry,
                  grandTotalTry: _grandTotalTry,
                ),
              ],
            ),
            const SizedBox(height: 20),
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
              key: const ValueKey('visit_submit_button'),
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(_isEdit ? Icons.save_outlined : Icons.build_outlined),
              label: Text(
                _isEdit ? 'Servis Formunu Güncelle' : 'Servis Formunu Kaydet',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MaterialCard extends StatelessWidget {
  final _MaterialRow row;
  final List<Product> products;
  final bool canDelete;
  final NumberFormat fmt;
  final double exchangeRate;
  final VoidCallback onDelete;
  final VoidCallback onChanged;
  final ValueChanged<int?> onProductSelected;

  const _MaterialCard({
    super.key,
    required this.row,
    required this.products,
    required this.canDelete,
    required this.fmt,
    required this.exchangeRate,
    required this.onDelete,
    required this.onChanged,
    required this.onProductSelected,
  });

  @override
  Widget build(BuildContext context) {
    final rowUnitTl = (row.unitPriceUsd * exchangeRate).round();
    final rowLineTl = (row.quantity * rowUnitTl).round();
    final selected = products
        .where((product) => product.id == row.selectedProductId)
        .firstOrNull;
    final name = TextFormField(
      controller: row.nameCtrl,
      decoration: const InputDecoration(labelText: 'Malzeme / Hizmet'),
      validator: (value) =>
          value == null || value.trim().isEmpty ? 'Zorunlu alan' : null,
      onChanged: (_) => onChanged(),
    );
    final qty = TextFormField(
      controller: row.qtyCtrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(labelText: 'Miktar'),
      onChanged: (_) => onChanged(),
    );
    final price = TextFormField(
      controller: row.priceCtrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(labelText: 'Birim (USD)'),
      onChanged: (_) => onChanged(),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD8E3EE)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ProductSearchField(
                      products: products,
                      selected: selected,
                      onSelected: (product) => onProductSelected(product.id),
                      onClear: () => onProductSelected(null),
                    ),
                  ),
                  if (canDelete) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Kalemi sil',
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              if (compact) ...[
                name,
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: qty),
                    const SizedBox(width: 10),
                    Expanded(child: price),
                  ],
                ),
              ] else
                Row(
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: 10),
                    SizedBox(width: 110, child: qty),
                    const SizedBox(width: 10),
                    SizedBox(width: 150, child: price),
                  ],
                ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  exchangeRate > 0
                      ? '${fmt.format(row.totalPriceUsd)} USD  •  Satır: ${formatCustomerTl(rowLineTl)}'
                      : '${fmt.format(row.totalPriceUsd)} USD',
                  style: const TextStyle(
                    color: AppTheme.textMedium,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VisitSummaryCard extends StatelessWidget {
  final double exchangeRate;
  final List<ServiceVisitItem> items;
  final double vatRate;
  final double materialTotalUsd;
  final double laborAmountUsd;
  final double vatTotalUsd;
  final double grandTotalUsd;
  final double materialTotalTry;
  final double laborAmountTry;
  final double vatTotalTry;
  final double grandTotalTry;

  const _VisitSummaryCard({
    required this.exchangeRate,
    required this.items,
    required this.vatRate,
    required this.materialTotalUsd,
    required this.laborAmountUsd,
    required this.vatTotalUsd,
    required this.grandTotalUsd,
    required this.materialTotalTry,
    required this.laborAmountTry,
    required this.vatTotalTry,
    required this.grandTotalTry,
  });

  static final _usd = NumberFormat('#,##0.00', 'tr_TR');

  @override
  Widget build(BuildContext context) {
    final pricing = ServiceVisitCustomerPricing.fromComponents(
      items: items,
      exchangeRate: exchangeRate,
      vatRate: vatRate,
      rawMaterialTry: materialTotalTry,
      rawLaborTry: laborAmountTry,
      rawVatTry: vatTotalTry,
      rawGrandTry: grandTotalTry,
    );
    const muted = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppTheme.textMedium,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF5FB),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // İç hesap: yalnız bu ekranda; müşteri belgesine ve cariye gitmez.
          Wrap(
            key: const ValueKey('visit_internal_calc'),
            spacing: 14,
            runSpacing: 4,
            children: [
              Text(
                'Malzeme ${_usd.format(materialTotalUsd)} USD',
                style: muted,
              ),
              Text('İşçilik ${_usd.format(laborAmountUsd)} USD', style: muted),
              Text('KDV ${_usd.format(vatTotalUsd)} USD', style: muted),
              Text(
                exchangeRate > 0
                    ? 'Kur ${_usd.format(exchangeRate)}'
                    : 'Kur yok',
                style: muted,
              ),
              if (exchangeRate > 0)
                Text(
                  'Hesaplanan ${formatCustomerTl(pricing.subtotalTl)}',
                  style: muted,
                ),
            ],
          ),
          const Divider(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Servis Bedeli',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF17304C),
                  ),
                ),
              ),
              Text(
                exchangeRate > 0 ? formatCustomerTl(pricing.grandTotalTl) : '-',
                key: const ValueKey('visit_final_total'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1F5EA8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Müşteri belgesinde ve caride yalnız bu tutar yer alır.',
            style: TextStyle(fontSize: 12, color: AppTheme.textLight),
          ),
        ],
      ),
    );
  }
}

class _MaterialRow {
  final TextEditingController codeCtrl;
  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController priceCtrl;
  int? selectedProductId;

  _MaterialRow({
    required this.codeCtrl,
    required this.nameCtrl,
    required this.qtyCtrl,
    required this.priceCtrl,
    this.selectedProductId,
  });

  factory _MaterialRow.empty() => _MaterialRow(
    codeCtrl: TextEditingController(),
    nameCtrl: TextEditingController(),
    qtyCtrl: TextEditingController(text: '1'),
    priceCtrl: TextEditingController(),
  );

  String get productCode => codeCtrl.text.trim();
  String get materialName => nameCtrl.text.trim();
  double get quantity =>
      double.tryParse(qtyCtrl.text.replaceAll(',', '.')) ?? 1;
  double get unitPriceUsd =>
      double.tryParse(priceCtrl.text.replaceAll(',', '.')) ?? 0;
  double get totalPriceUsd => quantity * unitPriceUsd;
  double unitPriceTry(double exchangeRate) => unitPriceUsd * exchangeRate;
  double totalPriceTry(double exchangeRate) => totalPriceUsd * exchangeRate;

  void dispose() {
    codeCtrl.dispose();
    nameCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
  }
}
