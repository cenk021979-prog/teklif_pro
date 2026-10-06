import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../core/workspace.dart';
import '../../providers/auth_provider.dart';
import '../../services/user_admin_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_shell.dart';

/// Yönetici: kullanıcılar ve yetkiler. Yetkisi olmayan bölüm kişinin ekranında
/// hiç görünmez; sunucu da reddeder.
class UsersScreen extends StatefulWidget {
  final UserAdminService? service;

  const UsersScreen({super.key, this.service});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  late final UserAdminService _service = widget.service ?? UserAdminService();
  List<AdminUser>? _users;
  String? _error;
  final Set<int> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final users = await _service.list();
      if (!mounted) return;
      setState(() {
        _users = users;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = parseApiError(e));
    }
  }

  Future<void> _update(
    AdminUser user, {
    List<String>? roles,
    bool? active,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final auth = context.read<AuthProvider>();
    setState(() => _busy.add(user.id));
    try {
      final saved = await _service.update(
        user.id,
        roles: roles,
        isActive: active,
      );
      if (!mounted) return;
      setState(() {
        _users = [for (final u in _users!) u.id == saved.id ? saved : u];
      });
      if (auth.user?.id == saved.id) await auth.refreshUser();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(parseApiError(e))));
    } finally {
      if (mounted) setState(() => _busy.remove(user.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return Scaffold(
      appBar: AppBar(title: const Text('Kullanıcılar ve Yetkiler')),
      drawer: const AppDrawer(currentRoute: '/kullanicilar'),
      body: RefreshIndicator(
        onRefresh: _load,
        child: AppScrollableBody(
          maxWidth: 860,
          children: [
            const Text(
              'Kişi yalnız yetkili olduğu bölümleri görür; diğerleri ekranında '
              'hiç yer almaz. Birden fazla yetki verilebilir.',
              style: TextStyle(color: AppTheme.textMedium),
            ),
            const SizedBox(height: 14),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppTheme.danger))
            else if (users == null)
              const Center(child: CircularProgressIndicator())
            else
              for (final user in users) ...[
                _UserCard(
                  key: ValueKey('users_card_${user.id}'),
                  user: user,
                  busy: _busy.contains(user.id),
                  onRoles: (roles) => _update(user, roles: roles),
                  onActive: (active) => _update(user, active: active),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  final AdminUser user;
  final bool busy;
  final ValueChanged<List<String>> onRoles;
  final ValueChanged<bool> onActive;

  const _UserCard({
    super.key,
    required this.user,
    required this.busy,
    required this.onRoles,
    required this.onActive,
  });

  @override
  Widget build(BuildContext context) {
    return AppSectionCard(
      icon: user.isActive ? Icons.person_outline : Icons.person_off_outlined,
      title: user.fullName,
      description: '${user.username} · ${user.email}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(user.isActive ? 'Etkin' : 'Pasif'),
          Switch(
            key: ValueKey('users_active_${user.id}'),
            value: user.isActive,
            onChanged: busy ? null : onActive,
          ),
        ],
      ),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final role in Workspace.all)
              FilterChip(
                key: ValueKey('users_role_${user.id}_$role'),
                label: Text(Workspace.labels[role]!),
                selected: user.roles.contains(role),
                onSelected: busy
                    ? null
                    : (on) => onRoles([
                        for (final r in Workspace.all)
                          if (r == role ? on : user.roles.contains(r)) r,
                      ]),
              ),
          ],
        ),
        if (user.startScreen != null) ...[
          const SizedBox(height: 8),
          Text(
            'Açılış: ${Workspace.labels[user.startScreen] ?? user.startScreen}',
            style: const TextStyle(color: AppTheme.textMedium, fontSize: 13),
          ),
        ],
      ],
    );
  }
}
