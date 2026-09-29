import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/branding.dart';
import '../../models/customer.dart';
import '../../models/quote.dart';
import '../../models/visit.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/quote_provider.dart';
import '../../providers/service_request_provider.dart';
import '../../providers/visit_provider.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_shell.dart';

/// Ana panel (TP-019B): üstte eylemler, ortada devam eden işler, altta canlı
/// sayılar. Program açılınca teklif hazırlamak tek tık uzaklıkta olmalı.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  Future<void> _loadAll({bool force = false}) async {
    final products = context.read<ProductProvider>();
    await Future.wait([
      context.read<CustomerProvider>().load(),
      context.read<ServiceRequestProvider>().load(),
      context.read<QuoteProvider>().load(),
      context.read<VisitProvider>().load(),
      // Katalog büyük; panel her açılışta yeniden indirmez.
      if (force || products.items.isEmpty) products.load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final customers = context.watch<CustomerProvider>().items;
    final requests = context.watch<ServiceRequestProvider>().items;
    final quoteProvider = context.watch<QuoteProvider>();
    final visits = context.watch<VisitProvider>().items;
    final productCount = context
        .watch<ProductProvider>()
        .items
        .where((product) => product.isActive)
        .length;

    final currentQuotes =
        quoteProvider.items
            .where((quote) => !quoteProvider.isHistoricalRevision(quote))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final pendingQuotes = currentQuotes
        .where((quote) => quote.status == 'draft' || quote.status == 'sent')
        .length;
    final openRequests = requests
        .where(
          (request) =>
              request.status == 'new' || request.status == 'in_progress',
        )
        .length;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekLater = today.add(const Duration(days: 8));
    final activeVisits =
        visits
            .where(
              (visit) =>
                  visit.status == 'in_progress' ||
                  (visit.status == 'scheduled' &&
                      !visit.scheduledDate.isBefore(today) &&
                      visit.scheduledDate.isBefore(weekLater)),
            )
            .toList()
          ..sort((a, b) => a.scheduledDate.compareTo(b.scheduledDate));

    return Scaffold(
      appBar: AppBar(
        title: Text(user?.companyName ?? 'Teklif Pro'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            icon: const Icon(Icons.refresh),
            onPressed: () => _loadAll(force: true),
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: const AppDrawer(currentRoute: '/panel'),
      body: RefreshIndicator(
        onRefresh: () => _loadAll(force: true),
        child: AppScrollableBody(
          maxWidth: 1120,
          children: [
            _HomeHeader(greeting: _greeting(), name: user?.fullName),
            const SizedBox(height: 14),
            const _PrimaryActions(),
            const SizedBox(height: 20),
            AppSectionCard(
              key: const ValueKey('home_recent_quotes'),
              icon: Icons.request_quote_outlined,
              title: 'Son Teklifler',
              trailing: TextButton(
                onPressed: () => context.go('/quotes'),
                child: const Text('Tümü'),
              ),
              children: [
                if (currentQuotes.isEmpty)
                  const _EmptyLine(
                    'Henüz teklif yok. İlk teklifi yukarıdaki "Teklif Hazırla" ile başlatın.',
                  )
                else
                  for (final quote in currentQuotes.take(5))
                    _QuoteRow(
                      quote: quote,
                      customerName: _customerName(quote, customers),
                    ),
              ],
            ),
            if (activeVisits.isNotEmpty) ...[
              const SizedBox(height: 16),
              AppSectionCard(
                key: const ValueKey('home_active_visits'),
                icon: Icons.build_circle_outlined,
                title: 'Bu Haftaki Servisler',
                trailing: TextButton(
                  onPressed: () => context.go('/visits'),
                  child: const Text('Tümü'),
                ),
                children: [
                  for (final visit in activeVisits.take(5))
                    _VisitRow(
                      visit: visit,
                      customerName:
                          visit.customerCompanyName ??
                          customers
                              .where((c) => c.id == visit.customerId)
                              .firstOrNull
                              ?.fullName ??
                          'Firma #${visit.customerId}',
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _StatTile(
                  key: const ValueKey('home_stat_customers'),
                  icon: Icons.people_alt_outlined,
                  label: 'Müşteri',
                  value: '${customers.length}',
                  onTap: () => context.go('/customers'),
                ),
                _StatTile(
                  key: const ValueKey('home_stat_products'),
                  icon: Icons.inventory_2_outlined,
                  label: 'Ürün',
                  value: '$productCount',
                  onTap: () => context.go('/products'),
                ),
                _StatTile(
                  key: const ValueKey('home_stat_pending_quotes'),
                  icon: Icons.hourglass_top_rounded,
                  label: 'Bekleyen Teklif',
                  value: '$pendingQuotes',
                  onTap: () => context.go('/quotes'),
                ),
                if (openRequests > 0)
                  _StatTile(
                    key: const ValueKey('home_stat_service_requests'),
                    icon: Icons.pending_actions_outlined,
                    label: 'Açık Talep',
                    value: '$openRequests',
                    onTap: () => context.go('/service-requests'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _customerName(Quote quote, List<Customer> customers) {
    final snapshot = quote.customerCompanyName?.trim();
    if (snapshot != null && snapshot.isNotEmpty) return snapshot;
    return customers
            .where((customer) => customer.id == quote.customerId)
            .firstOrNull
            ?.fullName ??
        'Firma #${quote.customerId}';
  }

  String _greeting() {
    final hour = TimeOfDay.now().hour;
    if (hour < 12) return 'Günaydın';
    if (hour < 18) return 'İyi günler';
    return 'İyi akşamlar';
  }
}

class _HomeHeader extends StatelessWidget {
  final String greeting;
  final String? name;

  const _HomeHeader({required this.greeting, this.name});

  @override
  Widget build(BuildContext context) {
    final who = (name ?? '').trim();
    return Row(
      children: [
        Image.asset(
          Branding.logoWideAsset,
          key: const ValueKey('home_logo'),
          height: 40,
          width: 40 * Branding.logoWideAspect,
          fit: BoxFit.contain,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            who.isEmpty ? greeting : '$greeting, $who',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.textDark,
            ),
          ),
        ),
      ],
    );
  }
}

class _PrimaryActions extends StatelessWidget {
  const _PrimaryActions();

  @override
  Widget build(BuildContext context) {
    const secondary = [
      (
        Icons.build_circle_outlined,
        'Servis Formu',
        '/visits/new',
        'home_action_visit',
      ),
      (
        Icons.person_add_alt_1_outlined,
        'Müşteri Ekle',
        '/customers/new',
        'home_action_customer',
      ),
      (
        Icons.add_box_outlined,
        'Ürün Ekle',
        '/products/new',
        'home_action_product',
      ),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          key: const ValueKey('home_action_quote'),
          onPressed: () => context.go('/quotes/new'),
          icon: const Icon(Icons.request_quote_outlined, size: 22),
          label: const Text('Teklif Hazırla'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 56),
            padding: const EdgeInsets.symmetric(horizontal: 28),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        for (final (icon, label, route, key) in secondary)
          OutlinedButton.icon(
            key: ValueKey(key),
            onPressed: () => context.go(route),
            icon: Icon(icon, size: 20),
            label: Text(label),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

class _QuoteRow extends StatelessWidget {
  final Quote quote;
  final String customerName;

  const _QuoteRow({required this.quote, required this.customerName});

  @override
  Widget build(BuildContext context) {
    final code = quote.quoteCode ?? 'Teklif';
    return _ListRow(
      key: ValueKey('home_quote_${quote.id}'),
      onTap: () => context.go('/quotes/${quote.id}'),
      title: quote.title,
      subtitle: '$code · $customerName',
      trailing: _StatusChip(
        label: quote.statusLabel,
        color: AppTheme.statusColor(quote.status),
      ),
    );
  }
}

class _VisitRow extends StatelessWidget {
  final ServiceVisit visit;
  final String customerName;

  const _VisitRow({required this.visit, required this.customerName});

  @override
  Widget build(BuildContext context) {
    final when = DateFormat(
      'dd MMM HH:mm',
      'tr_TR',
    ).format(visit.scheduledDate);
    return _ListRow(
      onTap: () => context.go('/visits/${visit.id}'),
      title: customerName,
      subtitle: '${visit.serviceCode ?? 'Servis'} · $when',
      trailing: _StatusChip(
        label: visit.statusLabel,
        color: AppTheme.statusColor(visit.status),
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  const _ListRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  final String message;

  const _EmptyLine(this.message);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        message,
        style: const TextStyle(fontSize: 13, color: AppTheme.textMedium),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  const _StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppTheme.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: AppTheme.primary),
              const SizedBox(width: 8),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textDark,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.textMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
