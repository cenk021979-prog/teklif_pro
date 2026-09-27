import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/api_exception.dart';
import '../../../models/quick_quote.dart';
import '../../../models/quote.dart';
import '../../../models/quote_template.dart';
import '../../../services/quote_template_service.dart';
import '../../widgets/destructive_confirm_dialog.dart';

Future<bool> showSaveQuoteTemplateDialog(
  BuildContext context, {
  required List<QuoteItem> items,
  required String title,
  QuoteTemplateService? service,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _SaveTemplateDialog(
        title: title,
        rows: items.map(QuoteTemplateRow.fromQuoteItem).toList(),
        service: service ?? QuoteTemplateService(),
      ),
    ) ??
    false;

Future<QuickQuoteDraft?> showSavedQuoteTemplatesDialog(
  BuildContext context, {
  QuoteTemplateService? service,
}) => showDialog<QuickQuoteDraft>(
  context: context,
  builder: (_) =>
      _SavedTemplatesDialog(service: service ?? QuoteTemplateService()),
);

class _SaveTemplateDialog extends StatefulWidget {
  final String title;
  final List<QuoteTemplateRow> rows;
  final QuoteTemplateService service;
  final int? id;
  const _SaveTemplateDialog({
    required this.title,
    required this.rows,
    required this.service,
    this.id,
  });
  @override
  State<_SaveTemplateDialog> createState() => _SaveTemplateDialogState();
}

class _SaveTemplateDialogState extends State<_SaveTemplateDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.title);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || widget.rows.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.save(
        title: _title.text,
        rows: widget.rows,
        id: widget.id,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = parseApiError(error);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.id == null ? 'Teklif Şablonunu Kaydet' : 'Şablon Adını Düzenle',
    ),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _title,
              autofocus: true,
              enabled: !_busy,
              maxLength: 255,
              decoration: const InputDecoration(labelText: 'Şablon adı'),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Şablon adı gerekli.' : null,
            ),
            const SizedBox(height: 12),
            Text(
              widget.rows.isEmpty
                  ? 'Önce teklif satırı ekleyin.'
                  : '${widget.rows.length} satır, miktar ve iskonto bilgileriyle kaydedilecek.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Şablon açılırken eşleşen ürünlerin güncel katalog fiyatları alınır. Önceki teklifler değişmez.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('Vazgeç'),
      ),
      FilledButton(
        onPressed: _busy || widget.rows.isEmpty ? null : _save,
        child: Text(_busy ? 'Kaydediliyor…' : 'Kaydet'),
      ),
    ],
  );
}

class _SavedTemplatesDialog extends StatefulWidget {
  final QuoteTemplateService service;
  const _SavedTemplatesDialog({required this.service});
  @override
  State<_SavedTemplatesDialog> createState() => _SavedTemplatesDialogState();
}

class _SavedTemplatesDialogState extends State<_SavedTemplatesDialog> {
  List<SavedQuoteTemplate> _templates = [];
  SavedQuoteTemplatePreview? _preview;
  bool _busy = true;
  String? _error;
  final _money = NumberFormat('#,##0.00', 'tr_TR');
  final _qty = NumberFormat('#,##0.####', 'tr_TR');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final templates = await widget.service.list();
      if (mounted) setState(() => _templates = templates);
    } catch (error) {
      if (mounted) setState(() => _error = parseApiError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(SavedQuoteTemplate template) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final preview = await widget.service.preview(template.id);
      if (mounted) setState(() => _preview = preview);
    } catch (error) {
      if (mounted) setState(() => _error = parseApiError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manage(SavedQuoteTemplate template, String action) async {
    if (action == 'rename') {
      final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _SaveTemplateDialog(
          title: template.title,
          rows: template.rows,
          service: widget.service,
          id: template.id,
        ),
      );
      if (saved == true && mounted) await _load();
      return;
    }
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Şablonu Sil',
      message:
          '${template.title} şablonu kaldırılsın mı? Önceki teklifler korunur.',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.delete(template.id);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = parseApiError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    return AlertDialog(
      title: Text(preview?.draft.title ?? 'Kaydedilmiş Teklif Şablonları'),
      content: SizedBox(
        width: 700,
        height: MediaQuery.sizeOf(context).height * .58,
        child: _busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Tekrar Dene'),
                    ),
                  ],
                  if (preview == null) ...[
                    const Text(
                      'Bir şablon seçin; eklemeden önce güncel fiyatları ve uyarıları inceleyin.',
                    ),
                    const SizedBox(height: 12),
                    if (_templates.isEmpty && _error == null)
                      const Text(
                        'Henüz şablon yok. Teklif formundaki satırları şablon olarak kaydedebilirsiniz.',
                      ),
                    for (final template in _templates)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(template.title),
                        subtitle: Text(
                          '${template.rows.length} satır • ${DateFormat('dd.MM.yyyy').format(template.updatedAt)}',
                        ),
                        onTap: () => _open(template),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Şablon işlemleri',
                          onSelected: (action) => _manage(template, action),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Adını Düzenle'),
                            ),
                            PopupMenuItem(value: 'delete', child: Text('Sil')),
                          ],
                        ),
                      ),
                  ] else ...[
                    for (final warning in preview.warnings)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          warning,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    for (
                      var index = 0;
                      index < preview.draft.items.length;
                      index++
                    )
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                preview.draft.items[index].description,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${_qty.format(preview.draft.items[index].quantity)} ${preview.draft.items[index].unit} • Net birim: ${_money.format(preview.draft.items[index].sourceUnitPrice ?? preview.draft.items[index].unitPriceUsd)} ${preview.draft.items[index].priceCurrency} • İskonto: %${_qty.format(preview.draft.items[index].discountRate)}',
                              ),
                              Text(switch (preview.priceSources[index]) {
                                'catalog' => 'Güncel katalog fiyatı',
                                'manual_conversion' => 'USD fiyatı girilmeli',
                                _ => 'Şablondaki kayıtlı fiyat',
                              }),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
      ),
      actions: [
        if (preview != null)
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _preview = null;
                    _error = null;
                  }),
            child: const Text('Şablonlara Dön'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Kapat'),
        ),
        if (preview != null)
          FilledButton(
            onPressed: _busy
                ? null
                : () => Navigator.of(context).pop(preview.draft),
            child: const Text('Satırları Ekle'),
          ),
      ],
    );
  }
}
