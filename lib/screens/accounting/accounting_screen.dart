import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/api_exception.dart';
import '../../models/customer.dart';
import '../../models/visit.dart';
import '../../services/accounting_service.dart';
import '../../services/customer_service.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_drawer.dart';
import '../widgets/destructive_confirm_dialog.dart';

class AccountingScreen extends StatefulWidget {
  const AccountingScreen({super.key});
  @override
  State<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends State<AccountingScreen> {
  final _service = AccountingService();
  final _money = NumberFormat('#,##0.00', 'tr_TR');
  List<Map<String, dynamic>> _services = [], _balances = [], _invoices = [];
  bool _loading = true;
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
      final lists = await Future.wait([
        _service.list('services'),
        _service.list('balances'),
        _service.list('incoming-invoices'),
      ]);
      if (mounted) {
        setState(() {
          _services = lists[0];
          _balances = lists[1];
          _invoices = lists[2];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = parseApiError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _form(String mode, {Map<String, dynamic>? record}) async {
    try {
      final customers = mode == 'payment'
          ? await CustomerService().list()
          : <Customer>[];
      if (!mounted) return;
      final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _AccountingForm(
          mode: mode,
          record: record,
          customers: customers,
          service: _service,
        ),
      );
      if (saved == true && mounted) await _load();
    } catch (e) {
      _notify(e);
    }
  }

  void _notify(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(parseApiError(error))));
    }
  }

  Future<void> _movements(Map<String, dynamic> balance) async {
    try {
      final movements = await _service.list(
        'movements',
        query: {
          'customer_id': balance['customer_id'],
          'currency': balance['currency'],
        },
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${balance['customer_name']} · ${balance['currency']}'),
          content: SizedBox(
            width: 650,
            height: MediaQuery.sizeOf(context).height * .55,
            child: ListView(
              children: [
                for (final m in movements)
                  ListTile(
                    title: Text(
                      '${m['kind'] == 'payment' ? 'Tahsilat' : 'Servis borcu'}: ${_money.format(m['amount'])} ${m['currency']}',
                    ),
                    subtitle: Text(
                      '${DateFormat('dd.MM.yyyy HH:mm').format(DateTime.parse(m['created_at']).toLocal())}\n${m['note'] ?? ''}',
                    ),
                    isThreeLine: true,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Kapat'),
            ),
          ],
        ),
      );
    } catch (e) {
      _notify(e);
    }
  }

  Future<void> _delete(Map<String, dynamic> invoice) async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Gelen Faturayı Kaldır',
      message: '${invoice['invoice_number']} numaralı fatura arşivlensin mi?',
    );
    if (!confirmed || !mounted) return;
    try {
      await _service.deleteIncoming(invoice['id']);
      if (mounted) await _load();
    } catch (e) {
      _notify(e);
    }
  }

  Widget _list(List<Widget> children, String empty) => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: children.isEmpty ? [Text(empty)] : children,
    ),
  );

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      drawer: const AppDrawer(currentRoute: '/accounting'),
      appBar: AppOperationAppBar(
        title: 'Muhasebe',
        actions: [
          IconButton(
            tooltip: 'Yenile',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: 'Servisten Gelenler'),
            Tab(text: 'Firma Bakiyeleri'),
            Tab(text: 'Gelen Faturalar'),
          ],
        ),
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
          : TabBarView(
              children: [
                _list([
                  for (final s in _services)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s['service_code']} · ${s['customer_name']}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              '${ServiceVisit.chargeTypeLabels[s['charge_type']] ?? s['charge_type']} · ${s['charge_type'] == 'paid' ? formatCustomerTl(s['grand_total'] as num) : '0 TL'}',
                            ),
                            if (s['approval'] != null)
                              Text(
                                'Onaylandı · ${_money.format(s['approval']['amount'])} ${s['approval']['currency']}',
                              ),
                            Wrap(
                              spacing: 8,
                              children: [
                                TextButton(
                                  onPressed: () =>
                                      context.push('/visits/${s['visit_id']}'),
                                  child: const Text('Servis Formu'),
                                ),
                                if (s['approval'] == null)
                                  FilledButton.tonal(
                                    onPressed: () =>
                                        _form('approval', record: s),
                                    child: const Text('Muhasebeye Onayla'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ], 'Tamamlanmış servis bulunmuyor.'),
                _list([
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: () => _form('payment'),
                      icon: const Icon(Icons.add),
                      label: const Text('Tahsilat Gir'),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Pozitif bakiye alacağınızı, negatif bakiye müşteri avansını gösterir. Para birimleri ayrı tutulur.',
                    ),
                  ),
                  if (_balances.isEmpty) const Text('Henüz cari hareket yok.'),
                  for (final b in _balances)
                    Card(
                      child: ListTile(
                        title: Text(
                          '${b['customer_name']} · ${_money.format(b['balance'])} ${b['currency']}',
                        ),
                        subtitle: Text(
                          'Borç ${_money.format(b['debit_total'])} · Tahsilat ${_money.format(b['payment_total'])}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _movements(b),
                      ),
                    ),
                ], ''),
                _list([
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _form('invoice'),
                        icon: const Icon(Icons.add),
                        label: const Text('Gelen Fatura Ekle'),
                      ),
                      // TP-023: fiş/fatura belgesinden düzenlenebilir taslak.
                      OutlinedButton.icon(
                        key: const ValueKey('accounting_documents'),
                        onPressed: () => context.push('/documents'),
                        icon: const Icon(Icons.document_scanner_outlined),
                        label: const Text('Belgeden Taslak'),
                      ),
                    ],
                  ),
                  if (_invoices.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Gelen fatura bulunmuyor.'),
                    ),
                  for (final inv in _invoices)
                    Card(
                      child: ListTile(
                        title: Text(
                          '${inv['supplier']} · ${inv['invoice_number']}',
                        ),
                        subtitle: Text(
                          '${_money.format(inv['amount'])} ${inv['currency']} · ${inv['paid'] == true ? 'Ödendi' : 'Ödenmedi'}\nVade: ${inv['due_date'] ?? '-'}',
                        ),
                        onTap: () => _form('invoice', record: inv),
                        trailing: IconButton(
                          tooltip: 'Arşivle',
                          onPressed: () => _delete(inv),
                          icon: const Icon(Icons.archive_outlined),
                        ),
                      ),
                    ),
                ], ''),
              ],
            ),
    ),
  );
}

class _AccountingForm extends StatefulWidget {
  final String mode;
  final Map<String, dynamic>? record;
  final List<Customer> customers;
  final AccountingService service;
  const _AccountingForm({
    required this.mode,
    this.record,
    required this.customers,
    required this.service,
  });
  @override
  State<_AccountingForm> createState() => _AccountingFormState();
}

class _AccountingFormState extends State<_AccountingForm> {
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  late String _currency = widget.record?['currency'] ?? 'USD';
  int? _customer;
  late bool _paid = widget.record?['paid'] == true;
  bool _busy = false;
  String? _error;
  late final String _key = _uuid();

  String _uuid() {
    final r = Random.secure();
    final bytes = List.generate(16, (_) => r.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final s = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
  }

  TextEditingController _controller(String key) => _fields.putIfAbsent(
    key,
    () => TextEditingController(
      text:
          widget.record?[key]?.toString() ??
          (key == 'invoice_date'
              ? DateFormat('yyyy-MM-dd').format(DateTime.now())
              : ''),
    ),
  );
  String _value(String key) => _controller(key).text.trim();
  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _text(
    String key,
    String label, {
    bool required = false,
    bool number = false,
    bool date = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: _controller(key),
      enabled: !_busy,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        helperText: date ? 'Örnek: 2026-09-20' : null,
      ),
      validator: (v) {
        final text = (v ?? '').trim();
        if (required && text.isEmpty) return 'Zorunlu alan';
        if (number && text.isNotEmpty) {
          final n = double.tryParse(text.replaceAll(',', '.'));
          if (n == null || !n.isFinite || n <= 0) return 'Pozitif tutar girin';
        }
        if (date && text.isNotEmpty) {
          try {
            DateFormat('yyyy-MM-dd').parseStrict(text);
          } catch (_) {
            return 'Geçerli tarih girin';
          }
        }
        return null;
      },
    ),
  );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.mode == 'payment') {
        await widget.service.payment({
          'customer_id': _customer,
          'currency': _currency,
          'amount': double.parse(_value('amount').replaceAll(',', '.')),
          'note': _value('note'),
          'idempotency_key': _key,
        });
      } else if (widget.mode == 'approval') {
        // TP-019D: servis cariye yalnız TL final servis bedeliyle yazılır.
        await widget.service.approve(widget.record!['visit_id'], {
          'currency': 'TRY',
        });
      } else {
        await widget.service.saveIncoming({
          'supplier': _value('supplier'),
          'invoice_number': _value('invoice_number'),
          'invoice_date': _value('invoice_date'),
          'due_date': _value('due_date').isEmpty ? null : _value('due_date'),
          'amount': double.parse(_value('amount').replaceAll(',', '.')),
          'currency': _currency,
          'paid': _paid,
          'notes': _value('notes'),
        }, id: widget.record?['id']);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = parseApiError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(switch (widget.mode) {
      'payment' => 'Tahsilat Gir',
      'approval' => 'Servis Muhasebe Onayı',
      _ => 'Gelen Fatura',
    }),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.mode == 'payment')
                DropdownButtonFormField<int>(
                  initialValue: _customer,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Firma'),
                  items: widget.customers
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            c.companyName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _customer = v),
                  validator: (v) => v == null ? 'Firma seçin' : null,
                ),
              if (widget.mode == 'invoice') ...[
                _text('supplier', 'Tedarikçi', required: true),
                _text('invoice_number', 'Fatura numarası', required: true),
                _text(
                  'invoice_date',
                  'Fatura tarihi',
                  required: true,
                  date: true,
                ),
                _text('due_date', 'Vade tarihi', date: true),
              ],
              if (widget.mode != 'approval')
                DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: const InputDecoration(labelText: 'Para birimi'),
                  items: ['USD', 'TRY', 'EUR']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _currency = v!),
                ),
              if (widget.mode != 'approval') ...[
                _text('amount', 'Tutar', required: true, number: true),
                _text(widget.mode == 'invoice' ? 'notes' : 'note', 'Açıklama'),
              ],
              if (widget.mode == 'invoice')
                CheckboxListTile(
                  value: _paid,
                  title: const Text('Ödendi'),
                  onChanged: _busy ? null : (v) => setState(() => _paid = v!),
                ),
              if (widget.mode == 'approval') ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    widget.record!['charge_type'] == 'paid'
                        ? 'Servis bedeli (${formatCustomerTl(widget.record!['grand_total'] as num)}) müşteri belgesindeki tutarla aynı şekilde TL cari borç olarak kaydedilir. Onaydan sonra servis formu değiştirilemez.'
                        : 'Bu servis ücretsiz olarak kayda alınır; cari borç oluşturulmaz.',
                  ),
                ),
              ],
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Vazgeç'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(
          _busy
              ? 'Kaydediliyor…'
              : widget.mode == 'approval'
              ? 'Onayla'
              : 'Kaydet',
        ),
      ),
    ],
  );
}
