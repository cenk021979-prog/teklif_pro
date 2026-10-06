import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/branding.dart';
import '../../core/constants.dart';
import '../../core/workspace.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import 'feedback_dialog.dart';

class AppDrawer extends StatelessWidget {
  final String currentRoute;

  const AppDrawer({super.key, required this.currentRoute});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;

    return Drawer(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 52, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTheme.primaryDark, AppTheme.primary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(Branding.logoAsset, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  user?.companyName ?? Branding.companyName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  user?.email ?? '',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                // Yetkisi olmayan bölüm hiç çizilmez (gri/pasif değil).
                _DrawerItem(
                  icon: Icons.home_outlined,
                  label: 'Ana Sayfa',
                  route: Workspace.homeRoute(user),
                  currentRoute: currentRoute,
                ),
                for (final group in _orderedGroups(user))
                  ..._visible(group, user, currentRoute),
                const _DrawerDivider(label: 'TERCİHLER'),
                _DrawerItem(
                  icon: Icons.person_outline,
                  label: 'Profilim',
                  route: '/profil',
                  currentRoute: currentRoute,
                ),
                if (AppConstants.deviceSessions)
                  _DrawerItem(
                    icon: Icons.devices_other_outlined,
                    label: 'Cihazlar',
                    route: '/devices',
                    currentRoute: currentRoute,
                  ),
                if (AppConstants.deviceSessions && !kIsWeb)
                  _DrawerItem(
                    icon: Icons.qr_code_scanner_outlined,
                    label: 'Karekodla Web Girişi',
                    route: '/devices/qr-login',
                    currentRoute: currentRoute,
                  ),
                if (AppConstants.pushNotifications)
                  _DrawerItem(
                    icon: Icons.notifications_outlined,
                    label: 'Bildirimler',
                    route: '/notifications',
                    currentRoute: currentRoute,
                  ),
                _DrawerItem(
                  icon: Icons.rate_review_outlined,
                  label: 'Geri Bildirim Notu',
                  route: '',
                  currentRoute: currentRoute,
                  onSelected: (ctx) =>
                      showFeedbackDialog(ctx, screen: currentRoute),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFFFEEEE),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: Color(0xFFEF4444),
                size: 18,
              ),
            ),
            title: const Text(
              'Çıkış Yap',
              style: TextStyle(
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            onTap: () async {
              Navigator.pop(context);
              await context.read<AuthProvider>().logout();
              if (context.mounted) {
                context.go('/');
              }
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// Menü grubu: başlık, gösterildiği çalışma alanı ve öğeleri (etiket, simge, rota).
class _MenuGroup {
  final String title;
  final String workspace;
  final List<(String, IconData, String)> items;

  const _MenuGroup(this.title, this.workspace, this.items);
}

const _groups = [
  _MenuGroup('SERVİS', Workspace.service, [
    ('Servis Talepleri', Icons.build_circle_outlined, '/service-requests'),
    ('Servis Formları', Icons.calendar_month_outlined, '/visits'),
  ]),
  _MenuGroup('SATIŞ', Workspace.sales, [
    ('Teklifler', Icons.request_quote_outlined, '/quotes'),
    ('Projeler', Icons.folder_copy_outlined, '/projects'),
    ('Fiyat Karşılaştırma', Icons.compare_arrows, '/quotes/compare'),
  ]),
  _MenuGroup('MÜŞTERİ VE KATALOG', '', [
    ('Firmalar', Icons.people_alt_outlined, '/customers'),
    ('Ürünler', Icons.inventory_2_outlined, '/products'),
  ]),
  _MenuGroup('MUHASEBE', Workspace.accounting, [
    ('Muhasebe', Icons.account_balance_outlined, '/accounting'),
    ('Faturalar', Icons.receipt_long_outlined, '/invoices'),
    ('Belgeler', Icons.document_scanner_outlined, '/documents'),
  ]),
  _MenuGroup('YÖNETİM', Workspace.admin, [
    (
      'Kullanıcılar ve Yetkiler',
      Icons.manage_accounts_outlined,
      '/kullanicilar',
    ),
    ('Yedek & Sistem', Icons.health_and_safety_outlined, '/system'),
  ]),
];

/// Kişinin açılış alanının grubu önce gelir; diğerleri sabit sırada.
List<_MenuGroup> _orderedGroups(User? user) {
  final home = user?.startScreen;
  return [
    ..._groups.where((g) => g.workspace == home),
    ..._groups.where((g) => g.workspace != home),
  ];
}

List<Widget> _visible(_MenuGroup group, User? user, String currentRoute) {
  final items = [
    for (final (label, icon, route) in group.items)
      if (Workspace.canOpen(user, route))
        _DrawerItem(
          icon: icon,
          label: label,
          route: route,
          currentRoute: currentRoute,
        ),
  ];
  if (items.isEmpty) return const [];
  return [_DrawerDivider(label: group.title), ...items];
}

class _DrawerDivider extends StatelessWidget {
  final String label;

  const _DrawerDivider({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: AppTheme.textLight,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String route;
  final String currentRoute;

  /// Rota yerine bir işlem (ör. diyalog) açan girişler için.
  final void Function(BuildContext context)? onSelected;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.route,
    required this.currentRoute,
    this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = onSelected == null && currentRoute == route;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: ListTile(
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: isActive
                ? AppTheme.primary.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 20,
            color: isActive ? AppTheme.primary : AppTheme.textMedium,
          ),
        ),
        title: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive ? AppTheme.primary : AppTheme.textDark,
          ),
        ),
        tileColor: isActive
            ? AppTheme.primary.withValues(alpha: 0.07)
            : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        dense: true,
        onTap: () {
          // Çekmece kapanınca bu context ölür; diyalog Scaffold'un üstünden açılır.
          final host = Scaffold.maybeOf(context)?.context ?? context;
          Navigator.pop(context);
          if (onSelected != null) {
            onSelected!(host);
          } else if (!isActive) {
            context.go(route);
          }
        },
      ),
    );
  }
}
