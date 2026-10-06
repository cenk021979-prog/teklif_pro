import '../core/api_client.dart';

/// Yönetici: kullanıcı ve yetki yönetimi.
class AdminUser {
  final int id;
  final String username;
  final String email;
  final String fullName;
  final bool isActive;
  final List<String> roles;
  final String? startScreen;

  const AdminUser({
    required this.id,
    required this.username,
    required this.email,
    required this.fullName,
    required this.isActive,
    required this.roles,
    this.startScreen,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
    id: json['id'] as int,
    username: json['username'] as String,
    email: json['email'] as String,
    fullName: json['full_name'] as String,
    isActive: json['is_active'] as bool? ?? true,
    roles: [for (final r in (json['roles'] as List? ?? const [])) r.toString()],
    startScreen: json['start_screen'] as String?,
  );
}

class Technician {
  final int id;
  final String fullName;

  const Technician({required this.id, required this.fullName});
}

class UserAdminService {
  Future<List<AdminUser>> list() async {
    final res = await ApiClient.instance.get('/users');
    return [
      for (final e in res.data as List)
        AdminUser.fromJson(Map<String, dynamic>.from(e as Map)),
    ];
  }

  Future<AdminUser> update(
    int id, {
    List<String>? roles,
    bool? isActive,
  }) async {
    final res = await ApiClient.instance.patch(
      '/users/$id',
      data: {'roles': ?roles, 'is_active': ?isActive},
    );
    return AdminUser.fromJson(Map<String, dynamic>.from(res.data));
  }

  /// Servis takibine atanabilecek kişiler (Servis ya da Yönetici yetkili).
  Future<List<Technician>> technicians() async {
    final res = await ApiClient.instance.get('/users/technicians');
    return [
      for (final e in res.data as List)
        Technician(
          id: (e as Map)['id'] as int,
          fullName: e['full_name'] as String,
        ),
    ];
  }
}
