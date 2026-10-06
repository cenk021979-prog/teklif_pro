import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/customer.dart';
import '../../models/service_request.dart';
import '../../models/visit.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/service_request_provider.dart';
import '../../providers/visit_provider.dart';
import 'workspace_widgets.dart';

/// Servis çalışma alanı: Yeni Servis Formu, açık talepler, bugünkü ve son
/// yaptığım servisler, müşteri arama.
class ServiceHomeScreen extends StatefulWidget {
  const ServiceHomeScreen({super.key});

  @override
  State<ServiceHomeScreen> createState() => _ServiceHomeScreenState();
}

class _ServiceHomeScreenState extends State<ServiceHomeScreen> {
  static const openStatuses = {'new', 'quoted', 'in_progress'};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await Future.wait([
      context.read<CustomerProvider>().load(),
      context.read<ServiceRequestProvider>().load(),
      context.read<VisitProvider>().load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final customers = context.watch<CustomerProvider>().items;
    final requests = context.watch<ServiceRequestProvider>().items;
    final visits = context.watch<VisitProvider>().items;

    // Teknisyen kendi servislerini görür; Yönetici hepsini.
    final mine = user?.isAdmin == true
        ? visits
        : visits.where((v) => v.technicianUserId == user?.id).toList();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final todays =
        mine
            .where(
              (v) =>
                  v.status != 'cancelled' &&
                  !v.scheduledDate.isBefore(today) &&
                  v.scheduledDate.isBefore(tomorrow),
            )
            .toList()
          ..sort((a, b) => a.scheduledDate.compareTo(b.scheduledDate));
    final recent = mine.where((v) => v.status == 'completed').toList()
      ..sort(
        (a, b) => (b.actualDate ?? b.scheduledDate).compareTo(
          a.actualDate ?? a.scheduledDate,
        ),
      );
    // Bana atanan talepler önce; sonra yeniden eskiye.
    bool assignedToMe(ServiceRequest r) => r.assignedUserId == user?.id;
    final open = requests.where((r) => openStatuses.contains(r.status)).toList()
      ..sort((a, b) {
        final byMine = (assignedToMe(b) ? 1 : 0) - (assignedToMe(a) ? 1 : 0);
        return byMine != 0 ? byMine : b.createdAt.compareTo(a.createdAt);
      });

    return WorkspaceScaffold(
      title: 'Servis',
      route: '/servis',
      onRefresh: _load,
      children: [
        WorkspacePrimaryAction(
          key: const ValueKey('service_home_new_visit'),
          icon: Icons.build_circle_outlined,
          title: 'Yeni Servis Formu',
          subtitle: 'Firma, malzeme, yapılan işlem ve servis sonucu',
          onTap: () => context.go('/visits/new'),
        ),
        const SizedBox(height: 16),
        const CustomerQuickSearch(),
        WorkspaceSection(
          key: const ValueKey('service_home_open_requests'),
          icon: Icons.assignment_late_outlined,
          title: 'Açık Servis Talepleri (${open.length})',
          allRoute: '/service-requests',
          empty: 'Açık servis talebi yok.',
          rows: [
            for (final r in open.take(5))
              WorkspaceRow(
                title: r.title,
                subtitle: [
                  _customerName(r.customerId, customers),
                  r.statusLabel,
                  if (assignedToMe(r)) 'Bana atandı',
                  if ((r.neededParts ?? '').isNotEmpty)
                    'Parça: ${r.neededParts}',
                ].join(' · '),
                onTap: () => context.go('/service-requests/${r.id}'),
              ),
          ],
        ),
        WorkspaceSection(
          key: const ValueKey('service_home_today'),
          icon: Icons.today_outlined,
          title: 'Bugünkü Servisler',
          empty: 'Bugün planlı servis yok.',
          rows: [for (final v in todays) _visitRow(context, v, customers)],
        ),
        WorkspaceSection(
          key: const ValueKey('service_home_recent'),
          icon: Icons.history,
          title: 'Son Yaptığım Servisler',
          allRoute: '/visits',
          empty: 'Henüz kapatılmış servis yok.',
          rows: [
            for (final v in recent.take(5)) _visitRow(context, v, customers),
          ],
        ),
      ],
    );
  }

  Widget _visitRow(
    BuildContext context,
    ServiceVisit visit,
    List<Customer> customers,
  ) {
    final when = DateFormat(
      'dd MMM HH:mm',
      'tr_TR',
    ).format(visit.actualDate ?? visit.scheduledDate);
    return WorkspaceRow(
      title:
          visit.customerCompanyName ??
          _customerName(visit.customerId, customers),
      subtitle:
          '${visit.serviceCode ?? 'Servis'} · $when · ${visit.statusLabel}',
      subtitleColor: AppTheme.statusColor(visit.status),
      onTap: () => context.go('/visits/${visit.id}'),
    );
  }
}

String _customerName(int id, List<Customer> customers) {
  for (final c in customers) {
    if (c.id == id) return c.fullName;
  }
  return 'Müşteri #$id';
}
