class User {
  final int id;
  final String email;
  final String fullName;
  final String? phone;
  final String? companyName;
  final String? username;

  /// Yetkiler: sales / service / accounting / admin. Yetki alanı göndermeyen
  /// (eski) sunucuda kişi Yönetici sayılır: bugünkü davranış korunur.
  final List<String> roles;

  /// Etkin açılış ekranı (sunucu hesaplar).
  final String? startScreen;

  /// Açılış olarak seçilebilecek alanlar (yalnız yetkili olunanlar).
  final List<String> homes;

  User({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
    this.companyName,
    this.username,
    this.roles = const ['admin'],
    this.startScreen,
    this.homes = const ['admin', 'service', 'sales', 'accounting'],
  });

  bool get isAdmin => roles.contains('admin');

  /// Bu bölüm için yetkisi var mı? (Yönetici her bölüme girer.)
  bool can(String role) => isAdmin || roles.contains(role);

  factory User.fromJson(Map<String, dynamic> json) {
    final roles = json['roles'];
    final homes = json['homes'];
    return User(
      id: json['id'],
      email: json['email'],
      fullName: json['full_name'],
      phone: json['phone'],
      companyName: json['company_name'],
      username: json['username'],
      roles: roles is List
          ? roles.map((e) => e.toString()).toList()
          : const ['admin'],
      startScreen: json['start_screen'] as String?,
      homes: homes is List
          ? homes.map((e) => e.toString()).toList()
          : const ['admin', 'service', 'sales', 'accounting'],
    );
  }
}
