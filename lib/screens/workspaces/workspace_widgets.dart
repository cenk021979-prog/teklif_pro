import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_shell.dart';

/// Zaman bazlı selamlama (Günaydın / İyi günler / İyi akşamlar).
String timeGreeting([DateTime? now]) {
  final hour = (now ?? DateTime.now()).hour;
  if (hour < 12) return 'Günaydın';
  if (hour < 18) return 'İyi günler';
  return 'İyi akşamlar';
}

/// Çalışma alanı ana sayfalarının ortak iskeleti: başlık, menü, selamlama,
/// aşağı çekerek yenileme.
class WorkspaceScaffold extends StatelessWidget {
  final String title;
  final String route;
  final String? subtitle;
  final Future<void> Function() onRefresh;
  final List<Widget> children;

  const WorkspaceScaffold({
    super.key,
    required this.title,
    required this.route,
    required this.onRefresh,
    required this.children,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final firstName = (user?.fullName ?? '').split(' ').first;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            icon: const Icon(Icons.refresh),
            onPressed: onRefresh,
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: AppDrawer(currentRoute: route),
      body: RefreshIndicator(
        onRefresh: onRefresh,
        child: AppScrollableBody(
          maxWidth: 960,
          children: [
            Text(
              firstName.isEmpty
                  ? timeGreeting()
                  : '${timeGreeting()}, $firstName',
              key: const ValueKey('workspace_greeting'),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: const TextStyle(color: AppTheme.textMedium),
              ),
            ],
            const SizedBox(height: 16),
            ...children,
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Büyük ana eylem (Yeni Servis Formu, Yeni Teklif…).
class WorkspacePrimaryAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const WorkspacePrimaryAction({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color = AppTheme.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bölüm kartı: başlık, isteğe bağlı sayı ve "Tümü" bağlantısı, satırlar.
class WorkspaceSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? allRoute;
  final String empty;
  final List<Widget> rows;

  const WorkspaceSection({
    super.key,
    required this.title,
    required this.icon,
    required this.rows,
    this.allRoute,
    this.empty = 'Kayıt yok.',
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppSectionCard(
        icon: icon,
        title: title,
        trailing: allRoute == null
            ? null
            : TextButton(
                onPressed: () => context.go(allRoute!),
                child: const Text('Tümü'),
              ),
        children: rows.isEmpty
            ? [Text(empty, style: const TextStyle(color: AppTheme.textMedium))]
            : rows,
      ),
    );
  }
}

/// Bölüm satırı (en az 48dp dokunma alanı).
class WorkspaceRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? trailing;
  final Color? subtitleColor;
  final VoidCallback? onTap;

  const WorkspaceRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.subtitleColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 13,
                          color: subtitleColor ?? AppTheme.textMedium,
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sayı kutusu (bekleyen teklif, açık talep…). Değer alınamadıysa "—".
class WorkspaceCount extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  const WorkspaceCount({
    super.key,
    required this.label,
    required this.value,
    this.color = AppTheme.primary,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 104, minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                Text(label, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Müşteri arama: yazdıkça en çok 5 firma; seçince firma kartı açılır.
class CustomerQuickSearch extends StatefulWidget {
  const CustomerQuickSearch({super.key});

  @override
  State<CustomerQuickSearch> createState() => _CustomerQuickSearchState();
}

class _CustomerQuickSearchState extends State<CustomerQuickSearch> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _ctrl.text.trim().toLowerCase();
    final customers = context.watch<CustomerProvider>().items;
    final matches = query.length < 2
        ? const []
        : customers
              .where((c) => c.fullName.toLowerCase().contains(query))
              .take(5)
              .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('workspace_customer_search'),
            controller: _ctrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Müşteri ara',
            ),
          ),
          for (final customer in matches)
            WorkspaceRow(
              title: customer.fullName,
              onTap: () => context.go('/customers/${customer.id}'),
            ),
        ],
      ),
    );
  }
}
