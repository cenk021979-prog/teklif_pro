import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/quote.dart';
import '../../providers/customer_provider.dart';
import '../../providers/quote_provider.dart';
import 'workspace_widgets.dart';

/// Satış çalışma alanı: Yeni Teklif, müşteriler, bekleyen / onaylanan / son
/// teklifler.
class SalesHomeScreen extends StatefulWidget {
  const SalesHomeScreen({super.key});

  @override
  State<SalesHomeScreen> createState() => _SalesHomeScreenState();
}

class _SalesHomeScreenState extends State<SalesHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await Future.wait([
      context.read<QuoteProvider>().load(),
      context.read<CustomerProvider>().load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final quoteProvider = context.watch<QuoteProvider>();
    final customers = context.watch<CustomerProvider>().items;
    final current =
        quoteProvider.items
            .where((q) => !quoteProvider.isHistoricalRevision(q))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final pending = current
        .where((q) => q.status == 'draft' || q.status == 'sent')
        .toList();
    final accepted = current.where((q) => q.status == 'accepted').toList();

    return WorkspaceScaffold(
      title: 'Satış',
      route: '/satis',
      onRefresh: _load,
      children: [
        WorkspacePrimaryAction(
          key: const ValueKey('sales_home_new_quote'),
          icon: Icons.request_quote_outlined,
          title: 'Yeni Teklif',
          subtitle: 'Firma seç, ürün ekle, PDF hazırla',
          onTap: () => context.go('/quotes/new'),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            WorkspaceCount(
              key: const ValueKey('sales_home_pending_count'),
              label: 'Bekleyen teklif',
              value: '${pending.length}',
              color: AppTheme.statusColor('sent'),
              onTap: () => context.go('/quotes'),
            ),
            WorkspaceCount(
              key: const ValueKey('sales_home_accepted_count'),
              label: 'Onaylanan',
              value: '${accepted.length}',
              color: AppTheme.statusColor('accepted'),
              onTap: () => context.go('/quotes'),
            ),
            WorkspaceCount(
              label: 'Müşteri',
              value: '${customers.length}',
              onTap: () => context.go('/customers'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const CustomerQuickSearch(),
        WorkspaceSection(
          key: const ValueKey('sales_home_pending'),
          icon: Icons.hourglass_top_outlined,
          title: 'Bekleyen Teklifler',
          allRoute: '/quotes',
          empty: 'Bekleyen teklif yok.',
          rows: [for (final q in pending.take(5)) _quoteRow(context, q)],
        ),
        WorkspaceSection(
          key: const ValueKey('sales_home_accepted'),
          icon: Icons.verified_outlined,
          title: 'Onaylanan Teklifler',
          allRoute: '/quotes',
          empty: 'Onaylanan teklif yok.',
          rows: [for (final q in accepted.take(5)) _quoteRow(context, q)],
        ),
        WorkspaceSection(
          key: const ValueKey('sales_home_recent'),
          icon: Icons.history,
          title: 'Son Teklifler',
          allRoute: '/quotes',
          empty: 'Henüz teklif yok.',
          rows: [for (final q in current.take(5)) _quoteRow(context, q)],
        ),
      ],
    );
  }

  Widget _quoteRow(BuildContext context, Quote quote) {
    return WorkspaceRow(
      title: quote.title,
      subtitle:
          '${quote.quoteCode ?? 'Teklif'} · ${quote.customerCompanyName ?? 'Müşteri #${quote.customerId}'} · ${quote.statusLabel}',
      subtitleColor: AppTheme.statusColor(quote.status),
      onTap: () => context.go('/quotes/${quote.id}'),
    );
  }
}
