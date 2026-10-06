import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/quantity_format.dart';
import '../../models/visit.dart';
import '../../providers/product_provider.dart';
import '../../services/accounting_service.dart';
import '../../services/document_draft_service.dart';
import 'workspace_widgets.dart';

/// Muhasebe çalışma alanı: cari, alış/satış faturaları, tahsilat/ödeme,
/// belge inceleme, stok. Servis/teklif oluşturma düğmesi yoktur.
class AccountingHomeScreen extends StatefulWidget {
  final AccountingService? accounting;
  final DocumentDraftService? drafts;

  const AccountingHomeScreen({super.key, this.accounting, this.drafts});

  @override
  State<AccountingHomeScreen> createState() => _AccountingHomeScreenState();
}

class _AccountingHomeScreenState extends State<AccountingHomeScreen> {
  late final AccountingService _accounting =
      widget.accounting ?? AccountingService();
  late final DocumentDraftService _drafts =
      widget.drafts ?? DocumentDraftService();
  final _money = NumberFormat('#,##0.00', 'tr_TR');

  // null = alınamadı ("—" gösterilir).
  List<Map<String, dynamic>>? _services;
  List<Map<String, dynamic>>? _balances;
  List<DraftSummary>? _draftList;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<T?> _safe<T>(Future<T> Function() call) async {
    try {
      return await call();
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    final products = context.read<ProductProvider>();
    final results = await Future.wait<Object?>([
      _safe(() => _accounting.list('services')),
      _safe(() => _accounting.list('balances')),
      _safe(() => _drafts.list()),
      if (products.items.isEmpty) products.load(),
    ]);
    if (!mounted) return;
    setState(() {
      _services = results[0] as List<Map<String, dynamic>>?;
      _balances = results[1] as List<Map<String, dynamic>>?;
      _draftList = results[2] as List<DraftSummary>?;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lowStock = context
        .watch<ProductProvider>()
        .items
        .where((p) => p.isActive && p.isLowStock)
        .toList();
    final awaiting = _services
        ?.where((s) => s['approval'] == null && s['charge_type'] == 'paid')
        .toList();
    final openBalances = _balances
        ?.where((b) => ((b['balance'] as num?) ?? 0) != 0)
        .toList();
    final toReview = _draftList?.where((d) => d.status == 'draft').toList();

    String count(List? list) => list == null ? '—' : '${list.length}';

    return WorkspaceScaffold(
      title: 'Muhasebe',
      route: '/muhasebe',
      onRefresh: _load,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            WorkspaceCount(
              key: const ValueKey('accounting_home_awaiting_count'),
              label: 'Onay bekleyen servis',
              value: count(awaiting),
              color: AppTheme.statusColor('sent'),
              onTap: () => context.go('/accounting'),
            ),
            WorkspaceCount(
              label: 'İncelenecek belge',
              value: count(toReview),
              color: AppTheme.statusColor('draft'),
              onTap: () => context.go('/documents'),
            ),
            WorkspaceCount(
              label: 'Açık cari',
              value: count(openBalances),
              onTap: () => context.go('/accounting'),
            ),
            WorkspaceCount(
              label: 'Kritik stok',
              value: '${lowStock.length}',
              color: AppTheme.statusColor('rejected'),
              onTap: () => context.go('/products'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, icon, route) in const [
              (
                'Cari ve Tahsilat',
                Icons.account_balance_wallet_outlined,
                '/accounting',
              ),
              ('Faturalar', Icons.receipt_long_outlined, '/invoices'),
              ('Belge İnceleme', Icons.document_scanner_outlined, '/documents'),
              ('Stok', Icons.inventory_2_outlined, '/products'),
            ])
              OutlinedButton.icon(
                onPressed: () => context.go(route),
                icon: Icon(icon, size: 20),
                label: Text(label),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        WorkspaceSection(
          key: const ValueKey('accounting_home_awaiting'),
          icon: Icons.fact_check_outlined,
          title: 'Onay Bekleyen Servisler',
          allRoute: '/accounting',
          empty: awaiting == null
              ? 'Servis listesi alınamadı.'
              : 'Onay bekleyen ücretli servis yok.',
          rows: [
            for (final s in (awaiting ?? const []).take(5))
              WorkspaceRow(
                title: '${s['customer_name'] ?? 'Müşteri'}',
                subtitle: '${s['service_code'] ?? 'Servis'}',
                trailing: formatCustomerTl((s['grand_total'] as num?) ?? 0),
                onTap: () => context.go('/visits/${s['visit_id']}'),
              ),
          ],
        ),
        WorkspaceSection(
          key: const ValueKey('accounting_home_drafts'),
          icon: Icons.document_scanner_outlined,
          title: 'İncelenecek Belgeler',
          allRoute: '/documents',
          empty: toReview == null
              ? 'Belge listesi alınamadı.'
              : 'İncelenecek belge yok.',
          rows: [
            for (final d in (toReview ?? const <DraftSummary>[]).take(5))
              WorkspaceRow(
                title: d.supplierName ?? d.originalName ?? 'Belge #${d.id}',
                subtitle: [
                  if (d.invoiceNumber != null) d.invoiceNumber!,
                  if (d.flagCount > 0) '${d.flagCount} uyarı',
                ].join(' · '),
                trailing: d.grandTotal == null
                    ? null
                    : '${d.grandTotal} ${d.currency ?? ''}'.trim(),
                onTap: () => context.go('/documents/${d.id}'),
              ),
          ],
        ),
        WorkspaceSection(
          key: const ValueKey('accounting_home_balances'),
          icon: Icons.account_balance_outlined,
          title: 'Açık Cari',
          allRoute: '/accounting',
          empty: openBalances == null
              ? 'Cari listesi alınamadı.'
              : 'Açık cari yok.',
          rows: [
            for (final b in (openBalances ?? const []).take(5))
              WorkspaceRow(
                title: '${b['customer_name']}',
                trailing:
                    '${_money.format((b['balance'] as num?) ?? 0)} ${b['currency']}',
              ),
          ],
        ),
        WorkspaceSection(
          key: const ValueKey('accounting_home_low_stock'),
          icon: Icons.inventory_2_outlined,
          title: 'Kritik Stok',
          allRoute: '/products',
          empty: 'Kritik stokta ürün yok.',
          rows: [
            for (final p in lowStock.take(5))
              WorkspaceRow(
                title: p.name,
                subtitle: p.sku,
                trailing: formatQuantity(p.stockQuantity, unit: p.unit),
              ),
          ],
        ),
      ],
    );
  }
}
