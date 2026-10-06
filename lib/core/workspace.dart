import '../models/user.dart';

/// Çalışma alanları (yetkiler): Satış / Servis / Muhasebe / Yönetici.
///
/// Kararlar: docs/checkpoints/TP_ROL_VE_ACILIS_KARARLARI_2026-10-06.md.
/// Yetkisi olmayan bölüm ekranda hiç çizilmez; sunucu da reddeder (403).
/// Bu tablo backend `app/core/roles.py` MODULE_RULES ile aynı ilkeyi izler.
class Workspace {
  static const sales = 'sales';
  static const service = 'service';
  static const accounting = 'accounting';
  static const admin = 'admin';

  static const all = [sales, service, accounting, admin];

  static const labels = {
    sales: 'Satış',
    service: 'Servis',
    accounting: 'Muhasebe',
    admin: 'Yönetici',
  };

  static const homeRoutes = {
    sales: '/satis',
    service: '/servis',
    accounting: '/muhasebe',
    admin: '/yonetim',
  };

  /// Ekran rotası → gereken yetki (biri yeterli). `null` = oturum açmış herkes.
  /// Daha özel önek önce gelir; listede olmayan rota yalnız Yöneticiye açıktır.
  static final List<(String, Set<String>?)> _routeRules = [
    ('/profil', null),
    ('/panel', null),
    ('/customers', null),
    ('/satis', {sales}),
    ('/servis', {service}),
    ('/muhasebe', {accounting}),
    ('/yonetim', {admin}),
    ('/kullanicilar', {admin}),
    ('/system', {admin}),
    ('/quotes', {sales}),
    ('/projects', {sales}),
    ('/service-requests', {service}),
    ('/visits/new', {service}),
    ('/visits', {service, accounting}),
    ('/invoices', {accounting}),
    ('/accounting', {accounting}),
    ('/documents', {accounting}),
    ('/products', {sales, accounting}),
    ('/devices', null),
    ('/notifications', null),
  ];

  static Set<String>? _required(String location) {
    final path = location.split('?').first;
    for (final (prefix, roles) in _routeRules) {
      if (path == prefix || path.startsWith('$prefix/')) {
        // Servis formu düzenleme yalnız Servis yetkisiyle.
        if (prefix == '/visits' && path.endsWith('/edit')) return {service};
        return roles;
      }
    }
    return {admin};
  }

  /// Kullanıcı bu ekranı açabilir mi?
  static bool canOpen(User? user, String location) {
    if (user == null) return false;
    if (user.isAdmin) return true;
    final required = _required(location);
    if (required == null) return user.roles.isNotEmpty;
    return required.any(user.roles.contains);
  }

  /// Kişinin açılış ekranı (seçim yoksa ya da yetkisizse sıradaki uygun alan).
  static String homeRoute(User? user) {
    final start = user?.startScreen;
    if (start != null &&
        homeRoutes.containsKey(start) &&
        (user!.homes.contains(start))) {
      return homeRoutes[start]!;
    }
    for (final home in user?.homes ?? const <String>[]) {
      final route = homeRoutes[home];
      if (route != null) return route;
    }
    return '/profil';
  }
}
