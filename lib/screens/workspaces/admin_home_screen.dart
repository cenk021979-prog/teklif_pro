import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../providers/quote_provider.dart';
import '../../providers/service_request_provider.dart';
import '../../providers/visit_provider.dart';
import '../../services/document_draft_service.dart';
import 'workspace_widgets.dart';

/// Yönetici: sakin genel bakış. Bugünkü işler, bekleyen teklifler, açık
/// talepler, kısa özetler; kullanıcılar ve ayarlar.
class AdminHomeScreen extends StatefulWidget {
  final DocumentDraftService? drafts;

  const AdminHomeScreen({super.key, this.drafts});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  late final DocumentDraftService _drafts =
      widget.drafts ?? DocumentDraftService();
  int? _draftsToReview;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final drafts = _drafts.list().then<List<DraftSummary>?>(
      (list) => list,
      onError: (_) => null,
    );
    await Future.wait([
      context.read<QuoteProvider>().load(),
      context.read<ServiceRequestProvider>().load(),
      context.read<VisitProvider>().load(),
    ]);
    final list = await drafts;
    if (!mounted) return;
    setState(
      () => _draftsToReview = list?.where((d) => d.status == 'draft').length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final quoteProvider = context.watch<QuoteProvider>();
    final requests = context.watch<ServiceRequestProvider>().items;
    final visits = context.watch<VisitProvider>().items;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final todays =
        visits
            .where(
              (v) =>
                  v.status != 'cancelled' &&
                  !v.scheduledDate.isBefore(today) &&
                  v.scheduledDate.isBefore(tomorrow),
            )
            .toList()
          ..sort((a, b) => a.scheduledDate.compareTo(b.scheduledDate));
    final current = quoteProvider.items
        .where((q) => !quoteProvider.isHistoricalRevision(q))
        .toList();
    final pendingQuotes = current
        .where((q) => q.status == 'draft' || q.status == 'sent')
        .toList();
    final acceptedQuotes = current.where((q) => q.status == 'accepted').length;
    final openRequests = requests
        .where((r) => {'new', 'quoted', 'in_progress'}.contains(r.status))
        .length;
    final closedThisMonth = visits
        .where(
          (v) =>
              v.status == 'completed' &&
              !(v.actualDate ?? v.scheduledDate).isBefore(
                DateTime(now.year, now.month),
              ),
        )
        .length;

    return WorkspaceScaffold(
      title: 'Yönetim',
      route: '/yonetim',
      subtitle: DateFormat('d MMMM y, EEEE', 'tr_TR').format(now),
      onRefresh: _load,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            WorkspaceCount(
              key: const ValueKey('admin_home_today_count'),
              label: 'Bugünkü servis',
              value: '${todays.length}',
              onTap: () => context.go('/visits'),
            ),
            WorkspaceCount(
              label: 'Açık talep',
              value: '$openRequests',
              color: AppTheme.statusColor('new'),
              onTap: () => context.go('/service-requests'),
            ),
            WorkspaceCount(
              label: 'Bekleyen teklif',
              value: '${pendingQuotes.length}',
              color: AppTheme.statusColor('sent'),
              onTap: () => context.go('/quotes'),
            ),
            WorkspaceCount(
              label: 'İncelenecek belge',
              value: _draftsToReview == null ? '—' : '$_draftsToReview',
              color: AppTheme.statusColor('draft'),
              onTap: () => context.go('/documents'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        WorkspaceSection(
          key: const ValueKey('admin_home_today'),
          icon: Icons.today_outlined,
          title: 'Bugün',
          allRoute: '/visits',
          empty: 'Bugün planlı servis yok.',
          rows: [
            for (final v in todays.take(5))
              WorkspaceRow(
                title: v.customerCompanyName ?? 'Müşteri #${v.customerId}',
                subtitle:
                    '${DateFormat('HH:mm').format(v.scheduledDate)} · ${v.technicianName ?? 'Teknisyen atanmadı'} · ${v.statusLabel}',
                onTap: () => context.go('/visits/${v.id}'),
              ),
          ],
        ),
        WorkspaceSection(
          key: const ValueKey('admin_home_summaries'),
          icon: Icons.dashboard_outlined,
          title: 'Özet',
          rows: [
            WorkspaceRow(
              title: 'Satış',
              subtitle:
                  '${pendingQuotes.length} bekleyen · $acceptedQuotes onaylanan teklif',
              onTap: () => context.go('/satis'),
            ),
            WorkspaceRow(
              title: 'Servis',
              subtitle:
                  '$openRequests açık talep · bu ay $closedThisMonth servis kapandı',
              onTap: () => context.go('/servis'),
            ),
            WorkspaceRow(
              title: 'Muhasebe',
              subtitle: _draftsToReview == null
                  ? 'Cari, faturalar ve belge inceleme'
                  : '$_draftsToReview belge incelenmeyi bekliyor',
              onTap: () => context.go('/muhasebe'),
            ),
          ],
        ),
        WorkspaceSection(
          key: const ValueKey('admin_home_admin_links'),
          icon: Icons.admin_panel_settings_outlined,
          title: 'Kullanıcılar ve Ayarlar',
          rows: [
            WorkspaceRow(
              title: 'Kullanıcılar ve Yetkiler',
              subtitle: 'Kimin hangi bölümü göreceği',
              onTap: () => context.go('/kullanicilar'),
            ),
            WorkspaceRow(
              title: 'Yedek & Sistem',
              subtitle: 'Yedekleme ve sistem durumu',
              onTap: () => context.go('/system'),
            ),
          ],
        ),
      ],
    );
  }
}
