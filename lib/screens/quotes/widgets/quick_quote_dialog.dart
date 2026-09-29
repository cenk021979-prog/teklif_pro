import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/api_exception.dart';
import '../../../core/quantity_format.dart';
import '../../../models/product.dart';
import '../../../models/quick_quote.dart';
import '../../../services/quick_quote_service.dart';
import '../../../widgets/products/product_image.dart';

Future<QuickQuoteDraft?> showQuickQuoteDialog(
  BuildContext context, {
  QuickQuoteService? service,
}) => showDialog<QuickQuoteDraft>(
  context: context,
  builder: (_) => QuickQuoteDialog(service: service),
);

class QuickQuoteDialog extends StatefulWidget {
  final QuickQuoteService? service;
  const QuickQuoteDialog({super.key, this.service});

  @override
  State<QuickQuoteDialog> createState() => _QuickQuoteDialogState();
}

class _QuickQuoteDialogState extends State<QuickQuoteDialog> {
  final _form = GlobalKey<FormState>();
  final _selectionForm = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _numbers = <String, TextEditingController>{
    for (final entry in {
      'camera_qty': '4',
      'monitor_qty': '1',
      'entrance_qty': '1',
      'console_qty': '0',
      'detector_qty': '4',
      'keypad_qty': '1',
      'siren_qty': '1',
      'button_qty': '1',
      'recording_days': '30',
      'recording_percent': '100',
      'manual_bitrate_mbps': '',
      'disk_capacity_tb': '',
    }.entries)
      entry.key: TextEditingController(text: entry.value),
  };
  late final QuickQuoteService _service = widget.service ?? QuickQuoteService();
  List<QuickQuoteTemplate> _templates = [];
  String _templateId = 'IP_CAMERA';
  String _resolution = '4 MP';
  String _codec = 'H.265+';
  int _poePorts = 8;
  bool _includeRecorder = true;
  bool _includeHdd = true;
  bool _includePoe = true;
  bool _includeSpiral = false;
  bool _includeChannel = false;
  bool _busy = true;
  String? _error;
  QuickQuotePreview? _preview;
  final List<_Selection> _selections = [];
  final _fmt = NumberFormat('#,##0.##', 'tr_TR');

  QuickQuoteTemplate? get _template =>
      _templates.where((t) => t.id == _templateId).firstOrNull;
  bool get _camera => _template?.supportsStorage ?? false;
  bool get _analogCamera => _templateId == 'ANALOG_CAMERA';
  bool get _intercom => _templateId.contains('INTERCOM');
  bool get _fire => _templateId.contains('FIRE');

  @override
  void initState() {
    super.initState();
    _loadTemplates();
  }

  Future<void> _loadTemplates() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _service.templates();
      if (!mounted) return;
      setState(() {
        _templates = result;
        if (result.isNotEmpty && !result.any((t) => t.id == _templateId)) {
          _templateId = result.first.id;
        }
        if (result.isEmpty) _error = 'Hızlı teklif sistemleri bulunamadı.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = parseApiError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double _value(String key) =>
      double.parse(_numbers[key]!.text.trim().replaceAll(',', '.'));

  Future<void> _calculate() async {
    if (!_form.currentState!.validate()) return;
    final input = <String, dynamic>{
      'template_id': _templateId,
      if (_camera) ...{
        'camera_qty': _value('camera_qty').toInt(),
        'recording_days': _value('recording_days'),
        'resolution': _resolution,
        'codec': _codec,
        'recording_ratio': _value('recording_percent') / 100,
        if (_numbers['manual_bitrate_mbps']!.text.trim().isNotEmpty)
          'manual_bitrate_mbps': _value('manual_bitrate_mbps'),
        if (_numbers['disk_capacity_tb']!.text.trim().isNotEmpty)
          'disk_capacity_tb': _value('disk_capacity_tb'),
        'include_recorder': _includeRecorder,
        'include_hdd': _includeHdd,
      },
      if (_intercom) ...{
        'monitor_qty': _value('monitor_qty').toInt(),
        'entrance_qty': _value('entrance_qty').toInt(),
        'console_qty': _value('console_qty').toInt(),
      },
      if (!_camera && !_intercom) ...{
        'detector_qty': _value('detector_qty').toInt(),
        'siren_qty': _value('siren_qty').toInt(),
        if (_fire) 'button_qty': _value('button_qty').toInt(),
        if (!_fire) 'keypad_qty': _value('keypad_qty').toInt(),
      },
      'poe_ports': _poePorts,
      'include_poe_switch': _includePoe,
      'include_spiral': _includeSpiral,
      'include_channel': _includeChannel,
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final preview = await _service.preview(input);
      if (!mounted) return;
      setState(() {
        for (final selection in _selections) {
          selection.dispose();
        }
        _selections
          ..clear()
          ..addAll(preview.lines.map(_Selection.new));
        _preview = preview;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (e) {
      if (mounted) setState(() => _error = parseApiError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _apply() {
    if (!_selectionForm.currentState!.validate()) return;
    final included = _selections.where((s) => s.included).toList();
    if (included.isEmpty) {
      setState(() => _error = 'Teklife eklenecek en az bir kalem seçin.');
      return;
    }
    for (final s in included) {
      final pVal = double.tryParse(s.price.text.replaceAll(',', '.'));
      if (pVal == null || pVal <= 0) {
        setState(
          () => _error =
              '${s.line.label}: Fiyat gerekli / Katalog fiyatı tanımsız.',
        );
        return;
      }
    }
    Navigator.of(context).pop(
      QuickQuoteDraft(
        title: _preview!.title,
        customerNote: _camera
            ? 'Tahmini kayıt süresi: yaklaşık ${_fmt.format((_preview!.summary['requested_days'] as num?) ?? 0)} gün.\n'
                  'Bu sistem fiyat/performans odaklı minimum yeterli kayıt kapasitesine göre hazırlanmıştır. '
                  'Daha uzun kayıt süresi veya daha yüksek kayıt kalitesi istenirse HDD kapasitesi artırılabilir.\n'
                  'Kayıt süresi sahne hareketi ve görüntü koşullarına göre değişebilir.'
            : null,
        items: included.map((s) {
          final price = double.parse(s.price.text.replaceAll(',', '.'));
          final netPrice = price * (1 - s.discountValue / 100);
          return QuickQuoteDraftItem(
            product: s.product,
            productCode: s.product?.presentationCode,
            priceCurrency: s.currency,
            sourceListPrice: price,
            sourceUnitPrice: netPrice,
            discountRate: s.discountValue,
            description: s.product == null
                ? '${s.line.label} — Model seçilecek'
                : s.product!.quoteDescription,
            quantity: double.parse(s.quantity.text.replaceAll(',', '.')),
            unit: s.product?.unit ?? s.line.unit,
            unitPriceUsd: s.currency == 'USD' ? netPrice : 0,
            vatRate: s.product?.vatRate ?? 20,
          );
        }).toList(),
      ),
    );
  }

  @override
  void dispose() {
    for (final controller in _numbers.values) {
      controller.dispose();
    }
    for (final selection in _selections) {
      selection.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox(
        width: math.max(0, size.width - 24),
        height: math.max(0, size.height - 24),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.auto_fix_high),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Hızlı Teklif',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Kapat',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _preview == null
                      ? '1 / 2 · Sistem ve adetler'
                      : '2 / 2 · Ürün seçimi ve önizleme',
                ),
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            const Divider(),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_templates.isEmpty && !_busy)
                      OutlinedButton(
                        onPressed: _loadTemplates,
                        child: const Text('Tekrar dene'),
                      ),
                    if (_templates.isNotEmpty && _preview == null)
                      _buildInputs(),
                    if (_preview != null) _buildPreview(),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  if (_preview != null)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _preview = null;
                              _error = null;
                            }),
                      child: const Text('Geri'),
                    ),
                  const Spacer(),
                  Flexible(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      onPressed: _busy || _templates.isEmpty
                          ? null
                          : (_preview == null ? _calculate : _apply),
                      icon: Icon(
                        _preview == null
                            ? Icons.calculate_outlined
                            : Icons.playlist_add,
                      ),
                      label: Text(
                        _preview == null
                            ? 'Hesapla ve ürün seç'
                            : 'Teklife ekle',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputs() => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _templateId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Sistem türü',
            border: OutlineInputBorder(),
          ),
          items: _templates
              .map(
                (t) => DropdownMenuItem(
                  value: t.id,
                  child: Text(t.name, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: _busy
              ? null
              : (value) => setState(() => _templateId = value!),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 16,
          children: [
            if (_camera) ...[
              _number('camera_qty', 'Kamera adedi', max: 512),
              if (!_analogCamera) ...[
                _choice('Çözünürlük', _resolution, [
                  '2 MP',
                  '4 MP',
                  '5 MP',
                  '6 MP',
                  '8 MP',
                ], (v) => _resolution = v),
                _choice('Sıkıştırma', _codec, [
                  'H.265+',
                  'H.265',
                  'H.264',
                ], (v) => _codec = v),
              ],
              _number(
                'recording_days',
                'İstenen kayıt günü',
                decimal: true,
                max: 3650,
              ),
              _number(
                'recording_percent',
                'Kayıt oranı (%)',
                decimal: true,
                max: 100,
              ),
              _number(
                'manual_bitrate_mbps',
                'Kamera başına Mbps (isteğe bağlı)',
                decimal: true,
                optional: true,
                max: 1000,
              ),
              _number(
                'disk_capacity_tb',
                'Disk kapasitesi (TB) — Boş: Otomatik',
                decimal: true,
                optional: true,
                max: 100,
              ),
            ],
            if (_intercom) ...[
              _number('monitor_qty', 'İç monitör adedi', min: 0),
              _number('entrance_qty', 'Giriş paneli adedi', min: 0),
              _number('console_qty', 'Güvenlik konsolu adedi', min: 0),
            ],
            if (!_camera && !_intercom) ...[
              _number('detector_qty', 'Dedektör adedi'),
              _number('siren_qty', 'Siren adedi', min: 0),
              if (_fire) _number('button_qty', 'Yangın butonu adedi', min: 0),
              if (!_fire) _number('keypad_qty', 'Klavye adedi', min: 0),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (_camera) ...[
          _toggle(
            'Kayıt cihazı ekle',
            _includeRecorder,
            (v) => _includeRecorder = v,
          ),
          _toggle('Güvenlik diski ekle', _includeHdd, (v) => _includeHdd = v),
          const Text(
            'Kayıt hesabı seçtiğiniz gün sayısını doğrudan kullanır. '
            'Analog ekonomik profilde 1080p Lite / 15 fps / H.265 Pro+; IP sistemlerde seçilen çözünürlük için fiyat/performans profili uygulanır.',
          ),
        ],
        if (_template?.supportsPoe ?? false) ...[
          _toggle('PoE switch ekle', _includePoe, (v) => _includePoe = v),
          if (_includePoe)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: DropdownButtonFormField<int>(
                initialValue: _poePorts,
                decoration: const InputDecoration(
                  labelText: 'PoE uç portu + uplink',
                  border: OutlineInputBorder(),
                ),
                items: [4, 6, 8, 16]
                    .map(
                      (n) => DropdownMenuItem(value: n, child: Text('$n + 2')),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _poePorts = v!),
              ),
            ),
        ],
        _toggle('Spiral boru ekle', _includeSpiral, (v) => _includeSpiral = v),
        _toggle(
          'Kablo kanalı ekle',
          _includeChannel,
          (v) => _includeChannel = v,
        ),
        const SizedBox(height: 8),
        const Text(
          'Ürünleri sonraki adımda inceleyebilirsiniz. Bu işlem mevcut teklif kalemlerine yeni satırlar ekler.',
        ),
      ],
    ),
  );

  Widget _number(
    String key,
    String label, {
    bool decimal = false,
    bool optional = false,
    double min = 1,
    double max = 10000,
  }) => SizedBox(
    width: 260,
    child: TextFormField(
      key: ValueKey(key),
      controller: _numbers[key],
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: (text) {
        if (optional && (text ?? '').trim().isEmpty) return null;
        final value = double.tryParse((text ?? '').trim().replaceAll(',', '.'));
        if (value == null ||
            !value.isFinite ||
            value < min ||
            value > max ||
            (!decimal && value != value.truncateToDouble())) {
          return '$min–$max arası ${decimal ? 'sayı' : 'tam sayı'} girin.';
        }
        return null;
      },
    ),
  );

  Widget _choice(
    String label,
    String value,
    List<String> options,
    ValueChanged<String> change,
  ) => SizedBox(
    width: 260,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: options
          .map((o) => DropdownMenuItem(value: o, child: Text(o)))
          .toList(),
      onChanged: (v) => setState(() => change(v!)),
    ),
  );

  Widget _toggle(String label, bool value, ValueChanged<bool> change) =>
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(label),
        value: value,
        onChanged: (v) => setState(() => change(v!)),
      );

  Widget _buildPreview() {
    final summary = _preview!.summary;
    String n(String key) => _fmt.format((summary[key] as num?) ?? 0);
    return Form(
      key: _selectionForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_preview!.title, style: Theme.of(context).textTheme.titleMedium),
          if (_camera)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Tahmini kayıt süresi: yaklaşık ${n('requested_days')} gün · '
                '${n('storage_tb')} TB ihtiyaç · '
                '${summary['disk_capacity_tb'] != null ? '${n('disk_capacity_tb')} TB × ' : ''}'
                '${n('disk_count')} disk\n'
                '${n('network_mbps')} Mbps trafik · ${n('switch_speed_mbps')} Mbps uplink önerisi',
              ),
            ),
          if ((_template?.supportsPoe ?? false) && _includePoe)
            Text('PoE switch: ${n('switch_count')} adet'),
          for (final warning in _preview!.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('• $warning'),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Katalog fiyatı tanımsız olan veya serbest kalemler için birim fiyat elle girilmelidir. '
              'EUR ve TL ürünler kendi para biriminde eklenir; gerekli kurlar teklif formunda saklanır.',
            ),
          ),
          for (final selection in _selections) _buildSelection(selection),
        ],
      ),
    );
  }

  Widget _buildSelection(_Selection s) => Card(
    key: ValueKey('line_${s.line.key}'),
    margin: const EdgeInsets.only(bottom: 6),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWideRow = constraints.maxWidth >= 900;
          final fields = <Widget>[
            SizedBox(
              width: 210,
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: s.included,
                title: Tooltip(
                  message:
                      s.product?.offerDescription ??
                      s.product?.description ??
                      s.line.label,
                  child: Text(
                    s.line.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (v) => setState(() => s.included = v!),
              ),
            ),
            if (s.included && (s.hasImage || isWideRow))
              SizedBox(
                key: ValueKey('image_slot_${s.line.key}'),
                width: 52,
                height: 44,
                child: s.hasImage
                    ? ProductImage(
                        key: ValueKey('image_${s.line.key}_${s.product!.id}'),
                        product: s.product!,
                        size: 44,
                        showPlaceholder: false,
                      )
                    : const SizedBox.shrink(),
              ),
            if (s.included)
              SizedBox(
                width: 350,
                child: DropdownButtonFormField<int>(
                  key: ValueKey('${s.line.key}_${s.product?.id}'),
                  initialValue: s.product?.id ?? -1,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Model',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: -1,
                      child: Text('Model seçilecek / manuel fiyat'),
                    ),
                    for (final product in s.line.candidates)
                      DropdownMenuItem(
                        value: product.id,
                        child: Text(
                          product.selectionLabel,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) => setState(
                    () => s.select(
                      s.line.candidates.where((p) => p.id == id).firstOrNull,
                    ),
                  ),
                ),
              ),
            if (s.included)
              _compactNumberField(
                key: 'quantity_${s.line.key}',
                controller: s.quantity,
                label: 'Miktar',
                width: 92,
                validator: (v) => _validateNumber(v, positive: true),
              ),
            if (s.included)
              _compactNumberField(
                key: 'discount_${s.line.key}',
                controller: s.discount,
                label: 'İskonto %',
                width: 92,
                validator: (v) {
                  final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                  return value == null || value < 0 || value > 100
                      ? '0–100 girin'
                      : null;
                },
              ),
            if (s.included)
              _compactNumberField(
                key: 'price_${s.line.key}',
                controller: s.price,
                label: 'Birim fiyat (${s.currency})',
                width: 150,
                readOnly: s.hasCatalogPrice,
                helperText: s.hasCatalogPrice ? null : 'Fiyat gerekli',
                validator: (v) => _validateNumber(v, positive: true) == null
                    ? null
                    : 'Fiyat gerekli',
              ),
            if (s.included)
              SizedBox(
                width: 130,
                child: Text(
                  'Toplam\n${_fmt.format(s.total)} ${s.currency}',
                  key: ValueKey('total_${s.line.key}'),
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
          ];
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: fields,
          );
        },
      ),
    ),
  );

  Widget _compactNumberField({
    required String key,
    required TextEditingController controller,
    required String label,
    required double width,
    required String? Function(String?) validator,
    bool readOnly = false,
    String? helperText,
  }) => SizedBox(
    width: width,
    child: TextFormField(
      key: ValueKey(key),
      controller: controller,
      readOnly: readOnly,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        helperText: helperText,
      ),
      validator: validator,
      onChanged: (_) => setState(() {}),
    ),
  );

  String? _validateNumber(
    String? input, {
    bool positive = false,
    bool allowEmpty = false,
  }) {
    if (allowEmpty && (input ?? '').trim().isEmpty) return null;
    final value = double.tryParse((input ?? '').replaceAll(',', '.'));
    return value == null ||
            !value.isFinite ||
            value < 0 ||
            (positive && value == 0)
        ? 'Geçerli ${positive ? 'pozitif ' : ''}sayı girin.'
        : null;
  }
}

class _Selection {
  final QuickQuoteLine line;
  final TextEditingController quantity;
  final TextEditingController price = TextEditingController();
  final TextEditingController discount = TextEditingController(text: '0');
  bool included = true;
  Product? product;

  _Selection(this.line)
    : quantity = TextEditingController(
        text: formatQuantityInput(line.quantity),
      ) {
    select(
      line.candidates
          .where((p) => p.id == line.recommendedProductId)
          .firstOrNull,
    );
  }

  String get currency =>
      ['USD', 'EUR', 'TRY'].contains(product?.priceCurrency.toUpperCase())
      ? product!.priceCurrency.toUpperCase()
      : 'USD';

  bool get hasCatalogPrice =>
      product != null &&
      ['USD', 'EUR', 'TRY'].contains(product!.priceCurrency.toUpperCase()) &&
      (product!.listPrice ?? product!.servicePriceUsd) > 0;

  bool get hasImage => product?.hasValidImage ?? false;

  double get discountValue =>
      double.tryParse(discount.text.replaceAll(',', '.')) ?? 0;

  double get total {
    final qty = double.tryParse(quantity.text.replaceAll(',', '.')) ?? 0;
    final unitPrice = double.tryParse(price.text.replaceAll(',', '.')) ?? 0;
    return qty * unitPrice * (1 - discountValue / 100);
  }

  void select(Product? value) {
    product = value;
    price.text = hasCatalogPrice
        ? (product!.listPrice ?? product!.servicePriceUsd).toString()
        : '';
  }

  void dispose() {
    quantity.dispose();
    price.dispose();
    discount.dispose();
  }
}
