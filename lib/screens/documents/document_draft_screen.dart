import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../services/document_draft_service.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';

/// TP-023: belge taslağını önizle ve düzelt. Kayıt yalnız taslağı günceller;
/// muhasebe/stok kaydı ayrı bir onay adımıdır (TP-024).
class DocumentDraftScreen extends StatefulWidget {
  final int draftId;
  final DocumentDraftService? service;

  /// PDF ilk sayfa önizlemesi (testte devre dışı bırakılabilir).
  final Future<Uint8List?> Function(Uint8List pdf)? pdfPreview;

  const DocumentDraftScreen({
    super.key,
    required this.draftId,
    this.service,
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
  final int? productId;
  final TextEditingController description;
  final TextEditingController quantity;
  final TextEditingController unit;
  final TextEditingController unitPrice;
  final TextEditingController vatRate;
  final TextEditingController lineTotal;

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
      );

  List<TextEditingController> get all => [
    description,
    quantity,
    unit,
    unitPrice,
    vatRate,
    lineTotal,
  ];

  Map<String, dynamic> toJson() => {
    'description': description.text.trim(),
    'quantity': draftAmountFromInput(quantity.text),
    'unit': unit.text.trim().isEmpty ? null : unit.text.trim(),
    'unit_price': draftAmountFromInput(unitPrice.text),
    'vat_rate': draftAmountFromInput(vatRate.text),
    'line_total': draftAmountFromInput(lineTotal.text),
    'product_id': productId,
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
    ('grand_total', 'Genel Toplam'),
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final saved = await _service.update(
        widget.draftId,
        _payload(),
        reviewed: _reviewed.toList(),
      );
      if (!mounted) return;
      setState(() => _bind(saved));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Taslak kaydedildi')));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          buildErrorSnackBar('Taslak kaydedilemedi: ${parseApiError(error)}'),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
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
                  const SizedBox(height: 16),
                  if (draft.isEditable)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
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
                  else
                    Text(
                      'Bu taslak ${DocumentDraft.statusLabels[draft.status] ?? draft.status}; düzenlenemez.',
                      key: const ValueKey('document_read_only'),
                      style: const TextStyle(color: AppTheme.textMedium),
                    ),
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
    final color = flag == null
        ? null
        : (flag.isMissing ? AppTheme.danger : Colors.orange.shade800);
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
          'Turuncu: tahmin edildi, kontrol edin. Kırmızı: belgede bulunamadı.',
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
              style: TextStyle(
                color: flag.isMissing
                    ? AppTheme.danger
                    : Colors.orange.shade800,
              ),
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
            maxColumns: 5,
            minItemWidth: 90,
            children: [
              field(line.quantity, 'Miktar', number: true),
              field(line.unit, 'Birim'),
              field(line.unitPrice, 'Birim fiyat', number: true),
              field(line.vatRate, 'KDV %', number: true),
              field(line.lineTotal, 'Tutar', number: true),
            ],
          ),
        ],
      ),
    );
  }

  /// Tutarlılık uyarıları bilgilendirir; kaydı engellemez.
  Widget _buildChecks() {
    double? value(String? text) =>
        text == null || text.isEmpty ? null : double.tryParse(text);
    final subtotal = value(draftAmountFromInput(_ctrl['subtotal']!.text));
    final vat = value(draftAmountFromInput(_ctrl['vat_total']!.text));
    final grand = value(draftAmountFromInput(_ctrl['grand_total']!.text));
    final lineSum = _lines.fold<double>(
      0,
      (sum, l) => sum + (value(draftAmountFromInput(l.lineTotal.text)) ?? 0),
    );
    final warnings = <String>[
      if (subtotal != null &&
          vat != null &&
          grand != null &&
          (subtotal + vat - grand).abs() > 0.05)
        'Ara toplam + KDV genel toplamı tutmuyor.',
      if (_lines.isNotEmpty &&
          subtotal != null &&
          (lineSum - subtotal).abs() > 0.05)
        'Kalem tutarları toplamı (${lineSum.toStringAsFixed(2)}) ara toplamla aynı değil.',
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
