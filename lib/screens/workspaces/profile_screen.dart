import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../core/workspace.dart';
import '../../providers/auth_provider.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_shell.dart';

/// Profilim: yetkilerim (yalnız verilmiş olanlar) ve başlangıç ekranı seçimi.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? _choice;
  bool _saving = false;

  Future<void> _save(String start) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await context.read<AuthProvider>().setStartScreen(start);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Başlangıç ekranı: ${Workspace.labels[start] ?? start}',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(parseApiError(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final homes = user?.homes ?? const <String>[];
    final current = _choice ?? user?.startScreen ?? homes.firstOrNull;
    final roles = [
      for (final role in Workspace.all)
        if (user?.roles.contains(role) == true) role,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Profilim')),
      drawer: const AppDrawer(currentRoute: '/profil'),
      body: AppScrollableBody(
        maxWidth: 720,
        children: [
          AppSectionCard(
            icon: Icons.person_outline,
            title: user?.fullName ?? 'Kullanıcı',
            description: [
              if (user?.username != null) user!.username!,
              if (user?.email != null) user!.email,
            ].join(' · '),
            children: [
              const Text(
                'Yetkilerim',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final role in roles)
                    Chip(
                      key: ValueKey('profile_role_$role'),
                      label: Text(Workspace.labels[role] ?? role),
                    ),
                ],
              ),
              if (roles.isEmpty)
                const Text(
                  'Henüz yetki verilmemiş. Yöneticinize başvurun.',
                  style: TextStyle(color: AppTheme.textMedium),
                ),
            ],
          ),
          const SizedBox(height: 14),
          AppSectionCard(
            icon: Icons.home_outlined,
            title: 'Başlangıç Ekranı',
            description: 'Uygulama açıldığında ilk görünen çalışma alanı.',
            children: [
              if (homes.length <= 1)
                Text(
                  homes.isEmpty
                      ? 'Seçilebilecek çalışma alanı yok.'
                      : 'Açılış ekranınız: ${Workspace.labels[homes.first]}',
                )
              else ...[
                for (final home in homes)
                  ListTile(
                    key: ValueKey('profile_home_$home'),
                    contentPadding: EdgeInsets.zero,
                    minTileHeight: 48,
                    leading: Icon(
                      home == current
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: home == current ? AppTheme.secondary : null,
                    ),
                    title: Text(Workspace.labels[home] ?? home),
                    onTap: _saving
                        ? null
                        : () => setState(() => _choice = home),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton(
                      key: const ValueKey('profile_save_start'),
                      onPressed: _saving || current == null
                          ? null
                          : () => _save(current),
                      child: Text(_saving ? 'Kaydediliyor…' : 'Kaydet'),
                    ),
                    const SizedBox(width: 12),
                    TextButton(
                      onPressed: () => context.go(Workspace.homeRoute(user)),
                      child: const Text('Ana sayfaya git'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
