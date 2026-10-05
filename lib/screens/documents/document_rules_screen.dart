import 'package:flutter/material.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../services/document_draft_service.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';

/// TP-025: düzeltme kitaplığı. Onaylanan belgelerden çıkan tedarikçi
/// kuralları görünür, tek tek kapatılır/silinir; tamamı kapatılabilir.
class DocumentRulesScreen extends StatefulWidget {
  final DocumentDraftService? service;

  const DocumentRulesScreen({super.key, this.service});

  @override
  State<DocumentRulesScreen> createState() => _DocumentRulesScreenState();
}

class _DocumentRulesScreenState extends State<DocumentRulesScreen> {
  late final DocumentDraftService _service =
      widget.service ?? DocumentDraftService();
  bool? _enabled;
  List<Map<String, dynamic>> _rules = const [];
  List<Map<String, dynamic>> _corrections = const [];
  bool _loading = true;
  String? _error;

  static const _fieldLabels = {
    'supplier_name': 'Satıcı',
    'supplier_tax_id': 'VKN/TCKN',
    'invoice_number': 'Fatura no',
    'invoice_date': 'Tarih',
    'ettn': 'ETTN',
    'currency': 'Para birimi',
    'subtotal': 'Ara toplam',
    'vat_total': 'KDV',
    'grand_total': 'Genel toplam',
    'lines': 'Kalemler',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _service.suggestionsEnabled(),
        _service.rules(),
        _service.corrections(),
      ]);
      if (!mounted) return;
      setState(() {
        _enabled = results[0] as bool;
        _rules = results[1] as List<Map<String, dynamic>>;
        _corrections = results[2] as List<Map<String, dynamic>>;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = parseApiError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(buildErrorSnackBar(parseApiError(error)));
      }
    }
  }

  String _supplier(String key) => key.startsWith('vkn:')
      ? 'VKN ${key.substring(4)}'
      : key.replaceFirst('ad:', '');

  String _ruleText(Map<String, dynamic> r) {
    if (r['kind'] == 'supplier_name') {
      return 'Satıcı adı → ${r['target_value']}';
    }
    final factor = r['stock_factor'] as num?;
    final factorText = factor == null
        ? null
        : (factor == factor.roundToDouble()
              ? factor.toInt().toString()
              : factor.toString());
    return '"${r['source_text']}" → ${r['target_product_name'] ?? 'Ürün #${r['target_product_id']}'}'
        '${factor == null || factor == 1 ? '' : ' (1 birim = $factorText stok birimi)'}';
  }

  String _short(Object? value) {
    if (value is List) return '${value.length} kalem';
    final text = value?.toString() ?? '—';
    return text.length > 60 ? '${text.substring(0, 60)}…' : text;
  }

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final rule in _rules) {
      grouped.putIfAbsent(rule['supplier_key'] as String, () => []).add(rule);
    }
    return Scaffold(
      appBar: AppOperationAppBar(
        title: 'Düzeltme Kitaplığı',
        parentTitle: 'Belgeler',
        parentRoute: '/documents',
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: Text(_error!))
          : AppScrollableBody(
              maxWidth: 820,
              children: [
                AppSectionCard(
                  icon: Icons.rule,
                  title: 'Öneriler',
                  description:
                      'Onayladığınız belgelerden çıkarılan, tedarikçiye özel '
                      'eşleştirme kurallarıdır. Yapay zekâ eğitimi değildir: '
                      'yalnız aynı tedarikçiden gelen aynı kalem açıklaması '
                      'için önceki onayınızı öneri olarak getirir. Öneriler '
                      'onayınız olmadan kaydedilmez; veriler bu sunucuda kalır.',
                  children: [
                    SwitchListTile(
                      key: const ValueKey('documents_suggestions_switch'),
                      contentPadding: EdgeInsets.zero,
                      value: _enabled ?? true,
                      title: const Text('Önerileri kullan ve yeni kural çıkar'),
                      subtitle: const Text(
                        'Kapalıyken yeni belgelere öneri uygulanmaz ve onaydan '
                        'kural çıkarılmaz.',
                      ),
                      onChanged: (v) =>
                          _run(() => _service.setSuggestionsEnabled(v)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AppSectionCard(
                  icon: Icons.storefront_outlined,
                  title: 'Tedarikçi Kuralları (${_rules.length})',
                  children: [
                    if (_rules.isEmpty)
                      const Text(
                        'Henüz kural yok. Belgeden fatura onayladıkça oluşur.',
                        style: TextStyle(color: AppTheme.textMedium),
                      ),
                    for (final entry in grouped.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 4),
                        child: Text(
                          _supplier(entry.key),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      for (final rule in entry.value)
                        Row(
                          key: ValueKey('document_rule_${rule['id']}'),
                          children: [
                            Expanded(
                              child: Text(
                                '${_ruleText(rule)} · ${rule['uses_count']} kez önerildi',
                                style: TextStyle(
                                  color: rule['is_enabled'] == true
                                      ? AppTheme.textDark
                                      : AppTheme.textMedium,
                                ),
                              ),
                            ),
                            Switch(
                              key: ValueKey(
                                'document_rule_switch_${rule['id']}',
                              ),
                              value: rule['is_enabled'] == true,
                              onChanged: (v) => _run(
                                () => _service.setRuleEnabled(
                                  rule['id'] as int,
                                  v,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Kuralı sil',
                              onPressed: () async {
                                final ok = await showDestructiveConfirmDialog(
                                  context,
                                  title: 'Kuralı sil',
                                  message:
                                      'Kural silinir; onaylı kayıtlar '
                                      'etkilenmez.',
                                );
                                if (ok) {
                                  await _run(
                                    () =>
                                        _service.deleteRule(rule['id'] as int),
                                  );
                                }
                              },
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                AppSectionCard(
                  icon: Icons.fact_check_outlined,
                  title: 'Son Onaylı Düzeltmeler',
                  description:
                      'İlk okumada farklı olan ve sizin onayladığınız değerler.',
                  children: [
                    if (_corrections.isEmpty)
                      const Text(
                        'Henüz düzeltme yok.',
                        style: TextStyle(color: AppTheme.textMedium),
                      ),
                    for (final c in _corrections.take(30))
                      Text(
                        '${_supplier(c['supplier_key'] as String)} · '
                        '${_fieldLabels[c['field']] ?? c['field']}: '
                        '${_short(c['extracted_value'])} → ${_short(c['confirmed_value'])}',
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}
