import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/core/router.dart';
import 'package:teklif_pro/core/workspace.dart';
import 'package:teklif_pro/models/user.dart';

User person(List<String> roles, {String? start, List<String>? homes}) => User(
  id: 7,
  email: 'kisi@local.test',
  fullName: 'Kişi Deneme',
  roles: roles,
  startScreen: start,
  homes:
      homes ??
      [
        for (final h in ['admin', 'service', 'sales', 'accounting'])
          if (roles.contains(h) || roles.contains('admin')) h,
      ],
);

/// TP-019B + TP-ROLE-001: oturum açıksa tanıtım/giriş atlanır, kişi kendi
/// açılış ekranına gider; yetkisi olmayan bölüm açılmaz.
void main() {
  final admin = person(['admin'], start: 'admin');
  final tech = person(['service'], start: 'service', homes: ['service']);

  test(
    'oturum açıkken /, /panel ve giriş ekranları açılış ekranına yönlenir',
    () {
      for (final location in ['/', '/login', '/register', '/panel']) {
        expect(
          appRedirect(loggedIn: true, location: location, user: admin),
          '/yonetim',
          reason: location,
        );
        expect(
          appRedirect(loggedIn: true, location: location, user: tech),
          '/servis',
          reason: location,
        );
      }
    },
  );

  test('yetkili ekranlar yerinde kalır', () {
    for (final location in ['/quotes/new', '/visits/3', '/kullanicilar']) {
      expect(
        appRedirect(loggedIn: true, location: location, user: admin),
        isNull,
      );
    }
    for (final location in [
      '/servis',
      '/visits/new',
      '/visits/3/edit',
      '/customers/4',
      '/profil',
    ]) {
      expect(
        appRedirect(loggedIn: true, location: location, user: tech),
        isNull,
        reason: location,
      );
    }
  });

  test('yetkisi olmayan bölüm açılmaz, kişinin ana sayfasına döner', () {
    for (final location in [
      '/quotes/new',
      '/accounting',
      '/documents/2',
      '/kullanicilar',
      '/satis',
      '/system',
      '/bilinmeyen',
    ]) {
      expect(
        appRedirect(loggedIn: true, location: location, user: tech),
        '/servis',
        reason: location,
      );
    }
    final accountant = person(['accounting'], homes: ['accounting']);
    expect(
      appRedirect(loggedIn: true, location: '/visits/3', user: accountant),
      isNull,
    );
    expect(
      appRedirect(loggedIn: true, location: '/visits/3/edit', user: accountant),
      '/muhasebe',
    );
    expect(
      appRedirect(loggedIn: true, location: '/visits/new', user: accountant),
      '/muhasebe',
    );
  });

  test('sunucuda karşılığı olmayan ekranlar açılmaz', () {
    for (final location in [
      '/register',
      '/devices',
      '/devices/qr-login',
      '/notifications',
    ]) {
      expect(
        appRedirect(loggedIn: false, location: location),
        '/login',
        reason: location,
      );
      expect(
        appRedirect(loggedIn: true, location: location, user: admin),
        '/yonetim',
        reason: location,
      );
    }
  });

  test('oturum yokken korumalı ekranlar girişe, tanıtım açık kalır', () {
    expect(appRedirect(loggedIn: false, location: '/panel'), '/login');
    expect(appRedirect(loggedIn: false, location: '/quotes/new'), '/login');
    expect(appRedirect(loggedIn: false, location: '/servis'), '/login');
    expect(appRedirect(loggedIn: false, location: '/'), isNull);
    expect(appRedirect(loggedIn: false, location: '/login'), isNull);
  });

  group('Workspace', () {
    test('açılış: seçim yetkiliyse o, değilse sıradaki yetkili alan', () {
      final both = person(
        ['sales', 'service'],
        start: 'sales',
        homes: ['service', 'sales'],
      );
      expect(Workspace.homeRoute(both), '/satis');
      final stale = person(['service'], start: 'sales', homes: ['service']);
      expect(Workspace.homeRoute(stale), '/servis');
      expect(Workspace.homeRoute(person([], homes: [])), '/profil');
      expect(Workspace.homeRoute(null), '/profil');
    });

    test('iki yetki birleşir; Yönetici her yere girer', () {
      final both = person(['sales', 'service']);
      expect(Workspace.canOpen(both, '/quotes/9/edit'), isTrue);
      expect(Workspace.canOpen(both, '/service-requests/new'), isTrue);
      expect(Workspace.canOpen(both, '/invoices'), isFalse);
      expect(Workspace.canOpen(admin, '/bilinmeyen'), isTrue);
      expect(Workspace.canOpen(null, '/customers'), isFalse);
    });

    test('yetki alanı göndermeyen eski sunucuda kişi Yönetici sayılır', () {
      final legacy = User.fromJson({
        'id': 1,
        'email': 'c@x',
        'full_name': 'Cenk',
      });
      expect(legacy.isAdmin, isTrue);
      expect(Workspace.homeRoute(legacy), '/yonetim');
      final fresh = User.fromJson({
        'id': 2,
        'email': 's@x',
        'full_name': 'Servis',
        'roles': ['service'],
        'start_screen': 'service',
        'homes': ['service'],
      });
      expect(fresh.isAdmin, isFalse);
      expect(fresh.can('service'), isTrue);
      expect(fresh.can('sales'), isFalse);
    });
  });
}
