import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../models/product.dart';
import '../../services/document_draft_service.dart';
import '../../services/product_service.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';

/// TP-023: belge taslağını önizle ve düzelt. Kayıt yalnız taslağı günceller;
/// muhasebe/stok kaydı ayrı bir onay adımıdır (TP-024).
class DocumentDraftScreen extends StatefulWidget {
  final int draftId;
  final DocumentDraftService? service;

  /// Kalem ↔ ürün eşleştirmesi için katalog (testte sahte liste).
  final Future<List<Product>> Function()? loadProducts;

  /// PDF ilk sayfa önizlemesi (testte devre dışı bırakılabilir).
  final Future<Uint8List?> Function(Uint8List pdf)? pdfPreview;

  const DocumentDraftScreen({
    super.key,
    required this.draftId,
    this.service,
    this.loadProducts,
    this.pdfPreview,
  });

  @override
  State<DocumentDraftScreen> createState() => _DocumentDraftScreenState();
}

/// Ondalık metni Türkçe girişe çevirir ve geri alır; değer kaybı yok.
String draftAmountToInput(Object? value) =>
    value == null ? '' : value.toString().replaceAll('.', ',');

String? draftAmountFromInput(String text) {
  var value = text.trim().replaceAll(' ', '');
  if (value.isEmpty) return null;
  if (value.contains(',')) {
    value = value.replaceAll('.', '').replaceAll(',', '.');
  }
  return double.tryParse(value) == null ? '' : value;
}

String draftDateToInput(Object? iso) {
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})$',
  ).firstMatch(iso?.toString() ?? '');
  return match == null
      ? ''
      : '${match.group(3)}.${match.group(2)}.${match.group(1)}';
}

String? draftDateFromInput(String text) {
  final value = text.trim();
  if (value.isEmpty) return null;
  final match = RegExp(
    r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})$',
  ).firstMatch(value);
  if (match == null) return '';
  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);
  final date = DateTime.tryParse(
    '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
  );
  if (date == null || date.day != day || date.month != month) return '';
  return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

class _LineRow {
  /// Eşleşen ürün: onayda stoğa girer. Boşsa stoksuz gider kalemi.
  int? productId;
  final TextEditingController description;
  final TextEditingController quantity;
  final TextEditingController unit;
  final TextEditingController unitPrice;
  final TextEditingController vatRate;
  final TextEditingController lineTotal;

  /// Satır iskontosu (tutar): miktar × birim fiyat − iskonto = satır tutarı.
  final TextEditingController discountAmount;

  /// TP-025 birim kuralı: 1 belge birimi = kaç stok birimi (boş = 1).
  final TextEditingController stockFactor;

  _LineRow(Map<String, dynamic> json)
    : productId = json['product_id'] as int?,
      description = TextEditingController(
        text: json['description']?.toString() ?? '',
      ),
      quantity = TextEditingController(
        text: draftAmountToInput(json['quantity']),
      ),
      unit = TextEditingController(text: json['unit']?.toString() ?? ''),
      unitPrice = TextEditingController(
        text: draftAmountToInput(json['unit_price']),
      ),
      vatRate = TextEditingController(
        text: draftAmountToInput(json['vat_rate']),
      ),
      lineTotal = TextEditingController(
        text: draftAmountToInput(json['line_total']),
      ),
      discountAmount = TextEditingController(
        text: draftAmountToInput(json['discount_amount']),
      ),
      stockFactor = TextEditingController(
        text: draftAmountToInput(json['stock_factor']),
      );

  List<TextEditingController> get all => [
    description,
    quantity,
    unit,
    unitPrice,
    vatRate,
    lineTotal,
    discountAmount,
    stockFactor,
  ];

  Map<String, dynamic> toJson() => {
    'description': description.text.trim(),
    'quantity': draftAmountFromInput(quantity.text),
    'unit': unit.text.trim().isEmpty ? null : unit.text.trim(),
    'unit_price': draftAmountFromInput(unitPrice.text),
    'vat_rate': draftAmountFromInput(vatRate.text),
    'line_total': draftAmountFromInput(lineTotal.text),
    'discount_amount': draftAmountFromInput(discountAmount.text),
    'product_id': productId,
    'stock_factor': productId == null
        ? null
        : draftAmountFromInput(stockFactor.text),
  };

  void dispose() {
    for (final c in all) {
      c.dispose();
    }
  }
}

class _DocumentDraftScreenState extends State<DocumentDraftScreen> {
  static const _textFields = [
    ('supplier_name', 'Satıcı / Tedarikçi'),
    ('supplier_tax_id', 'VKN / TCKN'),
    ('invoice_number', 'Fatura / Fiş No'),
    ('invoice_date', 'Fatura Tarihi (GG.AA.YYYY)'),
    ('ettn', 'ETTN'),
  ];
  static const _amountFields = [
    ('subtotal', 'Ara Toplam (KDV hariç)'),
    ('vat_total', 'KDV Toplamı'),
    ('discount_total', 'Belge iskontosu (varsa)'),
    ('withholding_total', 'KDV tevkifatı (varsa)'),
    ('grand_total', 'Ödenecek Tutar'),
  ];

  late final DocumentDraftService _service =
      widget.service ?? DocumentDraftService();
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _ctrl = {};
  final Map<String, String> _initial = {};
  final List<_LineRow> _lines = [];
  final Set<String> _reviewed = {};
  String? _currency;
  DocumentDraft? _draft;
  DraftLedger? _ledger;
  List<Product>? _products;

  /// Onay anahtarı başarıya kadar korunur: bağlantı koparsa tekrar "Onayla"
  /// aynı anahtarla gider ve ikinci kayıt açmaz.
  String? _confirmKey;
  bool _confirming = false;
  Uint8List? _bytes;
  Uint8List? _pdfPage;
  bool _loading = true;
  bool _saving = false;
  bool _linesChanged = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final draft = await _service.get(widget.draftId);
      if (!mounted) return;
      setState(() => _bind(draft));
      _loadContent(draft);
      _loadLedger();
      if (_lines.any((l) => l.productId != null)) {
        _ensureProducts().catchError((Object _) => const <Product>[]);
      }
    } catch (error) {
      if (mounted) setState(() => _error = parseApiError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadContent(DocumentDraft draft) async {
    try {
      final bytes = await _service.content(draft.id);
      if (!mounted) return;
      setState(() => _bytes = bytes);
      if (draft.isPdf) {
        final preview = widget.pdfPreview ?? _rasterFirstPage;
        final page = await preview(bytes);
        if (mounted) setState(() => _pdfPage = page);
      }
    } catch (_) {
      // Önizleme olmadan da taslak düzenlenebilir.
    }
  }

  Future<void> _loadLedger() async {
    try {
      final ledger = await _service.ledger(widget.draftId);
      if (mounted) setState(() => _ledger = ledger);
    } catch (_) {
      // Geçmiş gösterilemese de taslak düzenlenebilir.
    }
  }

  Future<List<Product>> _ensureProducts() async {
    final loaded = _products;
    if (loaded != null) return loaded;
    final load = widget.loadProducts ?? () => ProductService().list();
    final products = await load();
    if (mounted) setState(() => _products = products);
    return products;
  }

  String? _productName(int? id) {
    if (id == null) return null;
    final product = _products?.where((p) => p.id == id).firstOrNull;
    if (product == null) return 'Ürün #$id';
    return product.displayName ?? product.name;
  }

  Future<void> _matchProduct(_LineRow line) async {
    final List<Product> products;
    try {
      products = await _ensureProducts();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          buildErrorSnackBar('Ürünler alınamadı: ${parseApiError(error)}'),
        );
      }
      return;
    }
    if (!mounted) return;
    final picked = await showDialog<Product>(
      context: context,
      builder: (_) => _ProductMatchDialog(
        products: products,
        initialQuery: line.description.text,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      line.productId = picked.id;
      _linesChanged = true;
    });
  }

  static Future<Uint8List?> _rasterFirstPage(Uint8List pdf) async {
    await for (final page in Printing.raster(pdf, pages: const [0], dpi: 110)) {
      return page.toPng();
    }
    return null;
  }

  void _bind(DocumentDraft draft) {
    _draft = draft;
    final f = draft.fields;
    for (final (name, _) in [..._textFields, ..._amountFields]) {
      final text = name == 'invoice_date'
          ? draftDateToInput(f[name])
          : _amountFields.any((a) => a.$1 == name)
          ? draftAmountToInput(f[name])
          : (f[name]?.toString() ?? '');
      (_ctrl[name] ??= TextEditingController()).text = text;
      _initial[name] = text;
    }
    _currency = f['currency'] as String?;
    _initial['currency'] = _currency ?? '';
    for (final line in _lines) {
      line.dispose();
    }
    _lines
      ..clear()
      ..addAll(
        ((f['lines'] as List?) ?? const []).map(
          (e) => _LineRow(Map<String, dynamic>.from(e as Map)),
        ),
      );
    _linesChanged = false;
    _reviewed.clear();
  }

  /// İşaret kullanıcı alanı değiştirince ya da "Doğru" deyince görünmez olur
  /// (sunucu da aynı kuralla işareti kaldırır).
  DraftFlag? _flag(String name) {
    final flag = _draft?.flags[name];
    if (flag == null || _reviewed.contains(name)) return null;
    if (name == 'lines') return _linesChanged ? null : flag;
    final now = name == 'currency' ? (_currency ?? '') : _ctrl[name]?.text;
    return now == _initial[name] ? flag : null;
  }

  Map<String, dynamic> _payload() => {
    for (final (name, _) in _textFields)
      name: name == 'invoice_date'
          ? draftDateFromInput(_ctrl[name]!.text)
          : (_ctrl[name]!.text.trim().isEmpty
                ? null
                : _ctrl[name]!.text.trim()),
    'currency': _currency,
    for (final (name, _) in _amountFields)
      name: draftAmountFromInput(_ctrl[name]!.text),
    'lines': _lines.map((l) => l.toJson()).toList(),
  };

  Future<void> _save() => _saveDraft();

  Future<bool> _saveDraft({bool announce = true}) async {
    if (!_formKey.currentState!.validate()) return false;
    setState(() => _saving = true);
    try {
      final saved = await _service.update(
        widget.draftId,
        _payload(),
        reviewed: _reviewed.toList(),
      );
      if (!mounted) return false;
      setState(() => _bind(saved));
      if (announce) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Taslak kaydedildi')));
      }
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          buildErrorSnackBar('Taslak kaydedilemedi: ${parseApiError(error)}'),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirm() async {
    // Önce ekrandaki düzeltmeler kaydedilir; onay sunucudaki taslağı işler.
    if (!await _saveDraft(announce: false) || !mounted) return;
    final draft = _draft!;
    final f = draft.fields;
    final lines = (f['lines'] as List?) ?? const [];
    final stockLines = lines.where((l) => (l as Map)['product_id'] != null);
    final options = await showDialog<_ConfirmOptions>(
      context: context,
      builder: (_) => _ConfirmDialog(
        summary: [
          '${f['supplier_name'] ?? '-'} · ${f['invoice_number'] ?? '-'}',
          'Genel toplam: ${f['grand_total'] ?? '-'} ${f['currency'] ?? ''}',
          '${lines.length} kalem · ${stockLines.length} kalem eşleşen '
              'ürünle stoğa girer',
          if (draft.flags.isNotEmpty)
            '${draft.flags.length} alan hâlâ kontrol işaretli',
        ],
      ),
    );
    if (options == null || !mounted) return;
    final key = _confirmKey ??= DocumentDraftService.newClientUid();
    setState(() => _confirming = true);
    try {
      final ledger = await _service.confirm(
        widget.draftId,
        idempotencyKey: key,
        dueDate: options.dueDate,
        paid: options.paid,
      );
      if (!mounted) return;
      _confirmKey = null;
      setState(() {
        _ledger = ledger;
        _bind(ledger.draft);
      });
      final entered = ledger.movements
          .where((m) => m['kind'] == 'purchase')
          .length;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Gelen fatura kaydedildi; $entered ürün stoğa girdi.',
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      final unknown = error is DioException && error.response == null;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          buildErrorSnackBar(
            unknown
                ? 'Sonuç doğrulanamadı (bağlantı). Tekrar "Onayla" güvenlidir; '
                      'aynı onay ikinci kez işlenmez.'
                : 'Onaylanmadı: ${parseApiError(error)} Hiçbir kayıt yapılmadı.',
          ),
        );
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _reverse() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _ReverseDialog(),
    );
    if (reason == null || !mounted) return;
    setState(() => _confirming = true);
    try {
      final ledger = await _service.reverse(widget.draftId, reason);
      if (!mounted) return;
      setState(() {
        _ledger = ledger;
        _bind(ledger.draft);
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Ters kayıt yapıldı; stok geri alındı. Taslak yeniden '
              'düzenlenebilir.',
            ),
          ),
        );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            buildErrorSnackBar(
              'Ters kayıt yapılamadı: ${parseApiError(error)}',
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _discard() async {
    final ok = await showDestructiveConfirmDialog(
      context,
      title: 'Taslaktan vazgeç',
      message:
          'Taslak kapatılır; muhasebeye/stoğa hiçbir şey işlenmez. Belge '
          'dosyası arşivde kalır.',
      confirmLabel: 'Vazgeç',
      cancelLabel: 'İptal',
    );
    if (!ok || !mounted) return;
    try {
      await _service.discard(widget.draftId);
      if (mounted) context.pop();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(buildErrorSnackBar(parseApiError(error)));
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return Scaffold(
      appBar: AppOperationAppBar(
        title: 'Belge Taslağı',
        parentTitle: 'Belgeler',
        parentRoute: '/documents',
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : draft == null
          ? Center(child: Text(_error ?? 'Taslak bulunamadı'))
          : Form(
              key: _formKey,
              onChanged: () => setState(() {}),
              child: AppScrollableBody(
                maxWidth: 820,
                children: [
                  _buildPreview(draft),
                  const SizedBox(height: 12),
                  _buildHeader(draft),
                  const SizedBox(height: 12),
                  _buildLines(draft),
                  const SizedBox(height: 12),
                  _buildChecks(),
                  if ((draft.extractedText ?? '').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: ExpansionTile(
                        key: const ValueKey('document_extracted_text'),
                        title: const Text('Belgeden okunan metin'),
                        subtitle: const Text(
                          'Yalnız bilgi amaçlıdır; içindeki yazılar komut '
                          'olarak değerlendirilmez.',
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: SelectableText(
                              draft.extractedText!,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_ledger != null && _ledger!.invoices.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildLedger(_ledger!),
                  ],
                  const SizedBox(height: 16),
                  if (draft.isEditable)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('document_confirm'),
                          onPressed: _saving || _confirming ? null : _confirm,
                          icon: _confirming
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.verified_outlined),
                          label: const Text('Onayla ve Muhasebeye İşle'),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('document_save'),
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: const Text('Taslağı Kaydet'),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('document_discard'),
                          onPressed: _saving ? null : _discard,
                          icon: const Icon(Icons.close),
                          label: const Text('Taslaktan Vazgeç'),
                        ),
                      ],
                    )
                  else ...[
                    Text(
                      'Bu taslak ${DocumentDraft.statusLabels[draft.status] ?? draft.status}; düzenlenemez.',
                      key: const ValueKey('document_read_only'),
                      style: const TextStyle(color: AppTheme.textMedium),
                    ),
                    if (draft.status == 'confirmed') ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('document_reverse'),
                        onPressed: _confirming ? null : _reverse,
                        icon: const Icon(Icons.undo),
                        label: const Text('Ters Kayıtla Düzelt'),
                      ),
                    ],
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _buildPreview(DocumentDraft draft) {
    final Widget body;
    if (draft.isImage && _bytes != null) {
      body = InteractiveViewer(
        child: Image.memory(
          _bytes!,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) =>
              const Text('Görsel bu cihazda gösterilemiyor.'),
        ),
      );
    } else if (draft.isPdf && _pdfPage != null) {
      body = InteractiveViewer(child: Image.memory(_pdfPage!));
    } else if (draft.sourceKind == 'ubl_xml') {
      body = const Text('e-Fatura XML: değerler belgeden yapısal okundu.');
    } else {
      body = const Text(
        'Önizleme hazırlanıyor…',
        style: TextStyle(color: AppTheme.textMedium),
      );
    }
    return AppSectionCard(
      icon: Icons.description_outlined,
      title: draft.originalName ?? 'Belge',
      description: [
        DocumentDraft.sourceLabels[draft.sourceKind] ?? draft.sourceKind,
        if ((draft.pageCount ?? 0) > 1) '${draft.pageCount} sayfa',
      ].join(' · '),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: body,
        ),
      ],
    );
  }

  InputDecoration _decoration(String name, String label) {
    final flag = _flag(name);
    final color = flag?.color;
    return InputDecoration(
      labelText: label,
      helperText: flag?.reason,
      helperMaxLines: 2,
      helperStyle: color == null ? null : TextStyle(color: color),
      enabledBorder: color == null
          ? null
          : OutlineInputBorder(borderSide: BorderSide(color: color)),
      suffixIcon: flag != null && !flag.isMissing && _draft!.isEditable
          ? IconButton(
              key: ValueKey('document_review_$name'),
              tooltip: 'Kontrol ettim, doğru',
              onPressed: () => setState(() => _reviewed.add(name)),
              icon: const Icon(Icons.check_circle_outline),
            )
          : null,
    );
  }

  Widget _buildHeader(DocumentDraft draft) {
    final editable = draft.isEditable;
    return AppSectionCard(
      icon: Icons.receipt_long_outlined,
      title: 'Fatura Bilgileri',
      description:
          'Turuncu: tahmin edildi. Kırmızı: belgede bulunamadı. Mavi: '
          'önceki onaydan öneri. Hepsini kontrol edin.',
      children: [
        for (final (name, label) in _textFields)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextFormField(
              key: ValueKey('document_field_$name'),
              controller: _ctrl[name],
              enabled: editable,
              decoration: _decoration(name, label),
              validator: (text) {
                if (name == 'invoice_date' &&
                    draftDateFromInput(text ?? '') == '') {
                  return 'Tarih GG.AA.YYYY biçiminde olmalı';
                }
                if (name == 'supplier_tax_id' &&
                    (text ?? '').trim().isNotEmpty &&
                    !RegExp(r'^\d{10,11}$').hasMatch(text!.trim())) {
                  return 'VKN 10, TCKN 11 haneli olmalı';
                }
                return null;
              },
            ),
          ),
        DropdownButtonFormField<String?>(
          key: const ValueKey('document_field_currency'),
          initialValue: _currency,
          decoration: _decoration('currency', 'Para birimi'),
          items: const [
            DropdownMenuItem(value: 'TRY', child: Text('TL')),
            DropdownMenuItem(value: 'USD', child: Text('USD')),
            DropdownMenuItem(value: 'EUR', child: Text('EUR')),
          ],
          onChanged: editable ? (v) => setState(() => _currency = v) : null,
        ),
        const SizedBox(height: 10),
        AdaptiveFieldRow(
          maxColumns: 3,
          minItemWidth: 160,
          children: [
            for (final (name, label) in _amountFields)
              TextFormField(
                key: ValueKey('document_field_$name'),
                controller: _ctrl[name],
                enabled: editable,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration(name, label),
                validator: (text) => draftAmountFromInput(text ?? '') == ''
                    ? 'Geçerli tutar girin'
                    : null,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildLines(DocumentDraft draft) {
    final editable = draft.isEditable;
    final flag = _flag('lines');
    return AppSectionCard(
      icon: Icons.list_alt_outlined,
      title: 'Kalemler (${_lines.length})',
      trailing: flag != null && !flag.isMissing && editable
          ? TextButton.icon(
              key: const ValueKey('document_review_lines'),
              onPressed: () => setState(() => _reviewed.add('lines')),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Kontrol ettim'),
            )
          : null,
      children: [
        if (flag != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              flag.reason,
              key: const ValueKey('document_lines_flag'),
              style: TextStyle(color: flag.color),
            ),
          ),
        for (final (index, line) in _lines.indexed)
          _buildLine(index, line, editable),
        if (editable)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('document_add_line'),
              onPressed: () => setState(() {
                _lines.add(_LineRow(const {}));
                _linesChanged = true;
              }),
              icon: const Icon(Icons.add),
              label: const Text('Kalem Ekle'),
            ),
          ),
      ],
    );
  }

  Widget _buildLine(int index, _LineRow line, bool editable) {
    void changed(String _) {
      if (!_linesChanged) setState(() => _linesChanged = true);
    }

    Widget field(
      TextEditingController c,
      String label, {
      bool number = false,
      String? key,
    }) => TextFormField(
      key: key == null ? null : ValueKey(key),
      controller: c,
      enabled: editable,
      onChanged: changed,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      decoration: InputDecoration(labelText: label, isDense: true),
      validator: number
          ? (text) => draftAmountFromInput(text ?? '') == '' ? 'Sayı' : null
          : null,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: field(
                  line.description,
                  'Açıklama',
                  key: 'document_line_${index}_description',
                ),
              ),
              if (editable)
                IconButton(
                  tooltip: 'Kalemi kaldır',
                  onPressed: () => setState(() {
                    _lines.remove(line);
                    line.dispose();
                    _linesChanged = true;
                  }),
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
          AdaptiveFieldRow(
            maxColumns: 6,
            minItemWidth: 90,
            children: [
              field(line.quantity, 'Miktar', number: true),
              field(line.unit, 'Birim'),
              field(line.unitPrice, 'Birim fiyat', number: true),
              field(
                line.discountAmount,
                'İskonto',
                number: true,
                key: 'document_line_${index}_discount',
              ),
              field(line.vatRate, 'KDV %', number: true),
              field(line.lineTotal, 'Tutar', number: true),
            ],
          ),
          Row(
            children: [
              Icon(
                line.productId == null
                    ? Icons.receipt_outlined
                    : Icons.inventory_2_outlined,
                size: 18,
                color: AppTheme.textMedium,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  line.productId == null
                      ? 'Stoksuz gider kalemi'
                      : 'Stoğa girer: ${_productName(line.productId)}',
                  key: ValueKey('document_line_${index}_product'),
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
              ),
              if (editable)
                TextButton(
                  key: ValueKey('document_line_${index}_match'),
                  onPressed: () => _matchProduct(line),
                  child: Text(
                    line.productId == null ? 'Ürün Eşleştir' : 'Değiştir',
                  ),
                ),
              if (line.productId != null)
                SizedBox(
                  width: 120,
                  child: TextFormField(
                    key: ValueKey('document_line_${index}_factor'),
                    controller: line.stockFactor,
                    enabled: editable,
                    onChanged: (_) {
                      if (!_linesChanged) setState(() => _linesChanged = true);
                    },
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Stok çarpanı',
                      hintText: '1',
                    ),
                    validator: (text) {
                      final v = draftAmountFromInput(text ?? '');
                      if (v == null) return null;
                      return v == '' || double.parse(v) <= 0 ? '> 0' : null;
                    },
                  ),
                ),
              if (editable && line.productId != null)
                IconButton(
                  tooltip: 'Eşleşmeyi kaldır',
                  onPressed: () => setState(() {
                    line.productId = null;
                    _linesChanged = true;
                  }),
                  icon: const Icon(Icons.link_off),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLedger(DraftLedger ledger) {
    return AppSectionCard(
      key: const ValueKey('document_ledger'),
      icon: Icons.history,
      title: 'Muhasebe ve Stok Kayıtları',
      description:
          'Ters kayıtlar silinmez; her değişiklik burada izlenir. Alış '
          'maliyeti ürün satış fiyatını değiştirmez.',
      children: [
        for (final invoice in ledger.invoices)
          Text(
            invoice['is_active'] == true
                ? 'Gelen fatura #${invoice['id']} · ${invoice['invoice_number']} · '
                      '${invoice['amount']} ${invoice['currency']}'
                : 'Ters kayıt: #${invoice['id']} · ${invoice['invoice_number']}'
                      ' · Neden: ${invoice['reversal_note'] ?? '-'}',
            style: TextStyle(
              color: invoice['is_active'] == true
                  ? AppTheme.textDark
                  : AppTheme.textMedium,
            ),
          ),
        if (ledger.movements.isNotEmpty) const Divider(),
        for (final m in ledger.movements)
          Text(
            '${m['product_name'] ?? 'Ürün #${m['product_id']}'}: '
            '${(m['quantity'] as num) > 0 ? '+' : ''}${m['quantity']}'
            '${m['kind'] == 'purchase_reversal' ? ' (ters kayıt)' : ''}'
            '${m['unit_cost'] == null ? '' : ' · alış ${m['unit_cost']} ${m['currency'] ?? ''}'}',
          ),
        if (ledger.expenseLines > 0)
          Text('${ledger.expenseLines} kalem stoksuz gider olarak işlendi.'),
      ],
    );
  }

  /// Tutarlılık uyarıları bilgilendirir; kaydı engellemez.
  Widget _buildChecks() {
    double? value(String? text) =>
        text == null || text.isEmpty ? null : double.tryParse(text);
    final subtotal = value(draftAmountFromInput(_ctrl['subtotal']!.text));
    final vat = value(draftAmountFromInput(_ctrl['vat_total']!.text));
    final grand = value(draftAmountFromInput(_ctrl['grand_total']!.text));
    final discount =
        value(draftAmountFromInput(_ctrl['discount_total']!.text)) ?? 0;
    final withholding =
        value(draftAmountFromInput(_ctrl['withholding_total']!.text)) ?? 0;
    final lineSum = _lines.fold<double>(
      0,
      (sum, l) => sum + (value(draftAmountFromInput(l.lineTotal.text)) ?? 0),
    );
    // Sunucu kuralıyla aynı: iskonto satırlara dağıtılmış ya da belge düzeyinde
    // olabilir; ödenecek = ara toplam + KDV − tevkifat.
    final linesMatch =
        subtotal == null ||
        (lineSum - subtotal).abs() <= 0.05 ||
        (discount > 0 && (lineSum - discount - subtotal).abs() <= 0.05);
    final warnings = <String>[
      if (subtotal != null &&
          vat != null &&
          grand != null &&
          (subtotal + vat - withholding - grand).abs() > 0.05)
        'Ara toplam + KDV − tevkifat ödenecek tutarı tutmuyor.',
      if (vat != null && withholding > vat + 0.02)
        'KDV tevkifatı KDV toplamından büyük olamaz.',
      if (_lines.isNotEmpty && !linesMatch)
        'Kalem tutarları toplamı (${lineSum.toStringAsFixed(2)}) ara toplamla '
            '(iskonto dahil) aynı değil.',
    ];
    if (warnings.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('document_checks'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final w in warnings)
          Text('⚠ $w', style: TextStyle(color: Colors.orange.shade800)),
      ],
    );
  }
}

class _ProductMatchDialog extends StatefulWidget {
  final List<Product> products;
  final String initialQuery;

  const _ProductMatchDialog({
    required this.products,
    required this.initialQuery,
  });

  @override
  State<_ProductMatchDialog> createState() => _ProductMatchDialogState();
}

class _ProductMatchDialogState extends State<_ProductMatchDialog> {
  late final _query = TextEditingController(
    text: widget.initialQuery.split(RegExp(r'\s+')).take(2).join(' '),
  );

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final terms = _query.text
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final matches = widget.products
        .where((p) {
          final hay = '${p.name} ${p.displayName ?? ''} ${p.sku}'.toLowerCase();
          return terms.every(hay.contains);
        })
        .take(50)
        .toList();
    return AlertDialog(
      title: const Text('Ürün eşleştir'),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const ValueKey('document_match_search'),
              controller: _query,
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Ürün adı veya kodu',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: matches.isEmpty
                  ? const Center(child: Text('Eşleşen ürün yok'))
                  : ListView(
                      children: [
                        for (final p in matches)
                          ListTile(
                            key: ValueKey('document_match_${p.id}'),
                            title: Text(p.displayName ?? p.name),
                            subtitle: Text(
                              '${p.sku} · stok ${p.stockQuantity}'
                              '${p.trackInventory ? '' : ' · stok takibi yok'}',
                            ),
                            onTap: () => Navigator.of(context).pop(p),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
      ],
    );
  }
}

class _ConfirmOptions {
  final String? dueDate;
  final bool paid;

  const _ConfirmOptions({this.dueDate, this.paid = false});
}

class _ConfirmDialog extends StatefulWidget {
  final List<String> summary;

  const _ConfirmDialog({required this.summary});

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  final _due = TextEditingController();
  bool _paid = false;
  String? _error;

  @override
  void dispose() {
    _due.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Muhasebeye ve stoğa işlensin mi?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in widget.summary) Text(line),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('document_confirm_due'),
            controller: _due,
            decoration: InputDecoration(
              labelText: 'Vade tarihi (GG.AA.YYYY, isteğe bağlı)',
              errorText: _error,
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _paid,
            onChanged: (v) => setState(() => _paid = v ?? false),
            title: const Text('Ödendi'),
          ),
          const Text(
            'Gelen fatura, kalemler ve stok girişi tek seferde yazılır; '
            'biri başarısız olursa hiçbiri kaydedilmez. GİB portalına '
            'gönderim yapılmaz.',
            style: TextStyle(fontSize: 12, color: AppTheme.textMedium),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          key: const ValueKey('document_confirm_ok'),
          onPressed: () {
            final due = draftDateFromInput(_due.text);
            if (due == '') {
              setState(() => _error = 'Tarih GG.AA.YYYY olmalı');
              return;
            }
            Navigator.of(
              context,
            ).pop(_ConfirmOptions(dueDate: due, paid: _paid));
          },
          child: const Text('Onayla'),
        ),
      ],
    );
  }
}

class _ReverseDialog extends StatefulWidget {
  const _ReverseDialog();

  @override
  State<_ReverseDialog> createState() => _ReverseDialogState();
}

class _ReverseDialogState extends State<_ReverseDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _reason.text.trim().length >= 3;
    return AlertDialog(
      title: const Text('Ters kayıtla düzelt'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Gelen fatura pasifleşir, stok girişleri ters hareketle geri '
            'alınır; kayıtlar silinmez. Taslak yeniden düzenlenebilir.',
          ),
          TextField(
            key: const ValueKey('document_reverse_reason'),
            controller: _reason,
            decoration: const InputDecoration(labelText: 'Neden (zorunlu)'),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          key: const ValueKey('document_reverse_ok'),
          onPressed: ok
              ? () => Navigator.of(context).pop(_reason.text.trim())
              : null,
          child: const Text('Ters Kayıt Yap'),
        ),
      ],
    );
  }
}
