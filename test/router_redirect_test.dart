import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/core/router.dart';

/// TP-019B: oturum açıksa tanıtım sayfası atlanır; program panelde açılır.
void main() {
  test('oturum açıkken / ve giriş ekranları panele yönlenir', () {
    for (final location in ['/', '/login', '/register']) {
      expect(
        appRedirect(loggedIn: true, location: location),
        '/panel',
        reason: location,
      );
    }
  });

  test('oturum açıkken diğer ekranlar yerinde kalır', () {
    for (final location in ['/panel', '/quotes/new', '/visits/3']) {
      expect(appRedirect(loggedIn: true, location: location), isNull);
    }
  });

  test('sunucuda karşılığı olmayan ekranlar açılmaz', () {
    for (final location in ['/register', '/devices', '/devices/qr-login', '/notifications']) {
      expect(appRedirect(loggedIn: false, location: location), '/login', reason: location);
      expect(appRedirect(loggedIn: true, location: location), '/panel', reason: location);
    }
  });

  test('oturum yokken korumalı ekranlar girişe, tanıtım açık kalır', () {
    expect(appRedirect(loggedIn: false, location: '/panel'), '/login');
    expect(appRedirect(loggedIn: false, location: '/quotes/new'), '/login');
    expect(appRedirect(loggedIn: false, location: '/'), isNull);
    expect(appRedirect(loggedIn: false, location: '/login'), isNull);
  });
}
