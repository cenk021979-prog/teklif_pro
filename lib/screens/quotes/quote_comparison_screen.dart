import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_exception.dart';
import '../../models/quote.dart';
import '../../services/project_service.dart';
import '../../services/quote_service.dart';
import '../widgets/app_bar.dart';

class QuoteComparisonScreen extends StatefulWidget {
  const QuoteComparisonScreen({super.key});
  @override
  State<QuoteComparisonScreen> createState() => _QuoteComparisonScreenState();
}

class _QuoteComparisonScreenState extends State<QuoteComparisonScreen> {
  List<Quote> _quotes = [];
  final _selected = <int>{};
  final _projectQuotes = <int>{};
  final _fmt = NumberFormat('#,##0.##', 'tr_TR');
  bool _includeProjects = false, _loading = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final quotes = await QuoteService().list();
      final projects = await ProjectService().list(includeInactive: true);
      if (!mounted) return;
      setState(() {
        _quotes = quotes;
        _projectQuotes
          ..clear()
          ..addAll(projects.expand((p) => p.sections.map((s) => s.quoteId)));
      });
    } catch (e) {
      if (mounted) setState(() => _error = parseApiError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _key(QuoteItem item) =>
      '${(item.productCode?.trim().isNotEmpty ?? false) ? item.productCode!.trim().toUpperCase() : item.description.trim().toLowerCase()}|${item.unit.toLowerCase()}';

  String _itemCellText(Quote q, String rowKey) {
    final matched = q.items.where((i) => _key(i) == rowKey).toList();
    if (matched.isEmpty) return '—';
    return matched
        .map(
          (i) =>
              '${_fmt.format(i.quantity)} ${i.unit} · %${_fmt.format(i.discountRate)} iskonto\n'
              'Net birim: ${_fmt.format(i.nativeUnitPrice)} ${i.priceCurrency}\n'
              'KDV hariç: ${_fmt.format(i.nativeSubtotal)} ${i.priceCurrency}',
        )
        .join('\n\n');
  }

  String _quoteTotalsSummary(Quote q) {
    final native = q.nativeTotals.entries
        .map((e) => '${_fmt.format(e.value)} ${e.key}')
        .join(' + ');
    final lines = <String>[
      if (native.isNotEmpty) 'Döviz: $native',
      if (q.totalAmount > 0) 'TL karşılığı: ${_fmt.format(q.totalAmount)} TRY',
    ];
    return lines.isEmpty ? '—' : lines.join('\n');
  }

  Widget _table(List<Quote> quotes) {
    final rows = <String, String>{};
    for (final q in quotes) {
      for (final item in q.items) {
        rows.putIfAbsent(
          _key(item),
          () => '${item.productCode ?? ''}\n${item.description}',
        );
      }
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: [
          const DataColumn(label: Text('Ürün / hizmet')),
          for (final q in quotes)
            DataColumn(
              label: SizedBox(
                width: 205,
                child: Text(
                  '${q.quoteCode ?? '#${q.id}'}\n${q.customerCompanyName ?? q.title}\n${DateFormat('dd.MM.yyyy').format(q.issuedAt ?? q.createdAt)}',
                ),
              ),
            ),
        ],
        dataRowMinHeight: 80,
        dataRowMaxHeight: double.infinity,
        rows: [
          for (final row in rows.entries)
            DataRow(
              cells: [
                DataCell(
                  SizedBox(
                    width: 220,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(row.value),
                    ),
                  ),
                ),
                for (final q in quotes)
                  DataCell(
                    SizedBox(
                      width: 205,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(_itemCellText(q, row.key)),
                      ),
                    ),
                  ),
              ],
            ),
          DataRow(
            cells: [
              const DataCell(
                SizedBox(
                  width: 220,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Genel Toplam (KDV dahil)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              for (final q in quotes)
                DataCell(
                  SizedBox(
                    width: 205,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        _quoteTotalsSummary(q),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _quotes
        .where((q) => _includeProjects || !_projectQuotes.contains(q.id))
        .toList();
    final chosen = visible.where((q) => _selected.contains(q.id)).toList();
    return Scaffold(
      appBar: const AppOperationAppBar(
        title: 'Fiyat Karşılaştırma',
        parentTitle: 'Teklifler',
        parentRoute: '/quotes',
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TextButton(
                    onPressed: _load,
                    child: const Text('Tekrar Dene'),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Karşılaştırmak için en fazla 6 teklif seçin. Fiyatlar teklifin kaydedildiği haliyle gösterilir; katalog değişiklikleri geçmiş fiyatları değiştirmez.',
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Proje tekliflerini dahil et'),
                  value: _includeProjects,
                  onChanged: (v) => setState(() => _includeProjects = v),
                ),
                SizedBox(
                  height: 240,
                  child: Card(
                    child: ListView(
                      children: [
                        if (visible.isEmpty)
                          const ListTile(
                            title: Text('Karşılaştırılacak teklif bulunmuyor.'),
                          ),
                        for (final q in visible)
                          CheckboxListTile(
                            value: _selected.contains(q.id),
                            title: Text(
                              '${q.quoteCode ?? '#${q.id}'} · ${q.title}',
                            ),
                            subtitle: Text(
                              '${q.customerCompanyName ?? 'Müşteri #${q.customerId}'} · ${q.statusLabel}',
                            ),
                            onChanged: (value) => setState(() {
                              if (value == false) {
                                _selected.remove(q.id);
                              } else if (chosen.length < 6) {
                                _selected.add(q.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (chosen.length < 2)
                  const Text('En az iki teklif seçin.')
                else
                  _table(chosen),
              ],
            ),
    );
  }
}
