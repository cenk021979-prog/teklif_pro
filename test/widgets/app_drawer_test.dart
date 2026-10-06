import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/constants.dart';
import 'package:teklif_pro/models/user.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/screens/widgets/app_drawer.dart';

/// Oturumdaki kişi sabit; sunucuya gitmez.
class _SignedIn extends AuthProvider {
  final User? signedIn;

  _SignedIn(this.signedIn);

  @override
  User? get user => signedIn;
}

User _person(List<String> roles, {String? start, List<String>? homes}) => User(
  id: 1,
  email: 'kisi@local.test',
  fullName: 'Kişi',
  roles: roles,
  startScreen: start,
  homes: homes ?? roles,
);

/// Çekmece: grup başlıkları, yetkili rotaların korunması, seçilen öğenin
/// doğru rotaya gitmesi, yetkisiz bölümün hiç çizilmemesi ve dar/kısa
/// ekranda kaydırarak erişilebilirlik.
void main() {
  final admin = _person(
    ['admin'],
    start: 'admin',
    homes: ['admin', 'service', 'sales', 'accounting'],
  );

  /// (etiket, rota) — Yönetici için bayraklardan bağımsız görünen, çekmece sırasıyla
  /// (açılış alanı YÖNETİM önce gelir).
  const alwaysVisible = <(String, String)>[
    ('Ana Sayfa', '/yonetim'),
    ('Kullanıcılar ve Yetkiler', '/kullanicilar'),
    ('Yedek & Sistem', '/system'),
    ('Servis Talepleri', '/service-requests'),
    ('Servis Formları', '/visits'),
    ('Teklifler', '/quotes'),
    ('Projeler', '/projects'),
    ('Fiyat Karşılaştırma', '/quotes/compare'),
    ('Firmalar', '/customers'),
    ('Ürünler', '/products'),
    ('Muhasebe', '/accounting'),
    ('Faturalar', '/invoices'),
    ('Belgeler', '/documents'),
    ('Profilim', '/profil'),
  ];

  const groupTitles = [
    'YÖNETİM',
    'SERVİS',
    'SATIŞ',
    'MÜŞTERİ VE KATALOG',
    'MUHASEBE',
    'TERCİHLER',
  ];

  late GoRouter router;

  Widget host(String route) => Scaffold(
    appBar: AppBar(title: Text('SAYFA $route')),
    drawer: AppDrawer(currentRoute: route),
    body: Text('HEDEF $route'),
  );

  Future<void> pumpDrawer(
    WidgetTester tester, {
    Size size = const Size(320, 420),
    String current = '/yonetim',
    double textScale = 1,
    User? user,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    router = GoRouter(
      initialLocation: current,
      routes: [
        for (final route in {
          for (final item in alwaysVisible) item.$2,
          '/servis',
          '/satis',
          '/muhasebe',
          '/devices',
          '/devices/qr-login',
          '/notifications',
        })
          GoRoute(path: route, builder: (_, _) => host(route)),
        GoRoute(path: '/', builder: (_, _) => const Text('GİRİŞ')),
      ],
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => _SignedIn(user ?? admin),
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDrawer(WidgetTester tester) async {
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pumpAndSettle();
  }

  Finder drawerScrollable() => find.descendant(
    of: find.byType(AppDrawer),
    matching: find.byType(Scrollable),
  );

  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      80,
      scrollable: drawerScrollable().first,
    );
    await tester.pumpAndSettle();
  }

  String location() =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;

  testWidgets('grup başlıkları dar ekranda kaydırılarak erişilir', (
    tester,
  ) async {
    await pumpDrawer(tester);
    await openDrawer(tester);

    // Kısa ekranda liste taşar: tamamı aynı anda sığmaz, kaydırma gerekir.
    final scrollable = tester.state<ScrollableState>(drawerScrollable().first);
    for (final title in groupTitles) {
      await reveal(tester, find.text(title));
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    expect(scrollable.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tüm yetkili rotalar korunur ve her öğe doğru rotaya gider', (
    tester,
  ) async {
    for (final (label, route) in alwaysVisible) {
      // Etkin rota kendisine gitmez; farklı bir sayfadan başlanır.
      final start = route == '/system' ? '/profil' : '/system';
      await pumpDrawer(tester, current: start);
      await openDrawer(tester);
      await reveal(tester, find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(location(), route, reason: label);
      expect(find.text('HEDEF $route'), findsOneWidget, reason: label);
      // Çekmece seçimden sonra kapanır.
      expect(find.byType(AppDrawer), findsNothing, reason: label);
    }
  });

  testWidgets('geçerli rota seçilirse sayfa değişmez, çekmece kapanır', (
    tester,
  ) async {
    await pumpDrawer(tester, current: '/quotes');
    await openDrawer(tester);
    await reveal(tester, find.text('Teklifler'));
    await tester.tap(find.text('Teklifler'));
    await tester.pumpAndSettle();
    expect(location(), '/quotes');
    expect(find.byType(AppDrawer), findsNothing);
  });

  testWidgets('bayrağa bağlı öğeler AppConstants koşuluna uyar', (
    tester,
  ) async {
    await pumpDrawer(tester);
    await openDrawer(tester);
    await reveal(tester, find.text('Yedek & Sistem'));
    expect(
      find.text('Cihazlar').evaluate().isNotEmpty,
      AppConstants.deviceSessions,
    );
    expect(
      find.text('Bildirimler').evaluate().isNotEmpty,
      AppConstants.pushNotifications,
    );
    // Bayraklar const; kapalı değerlerde öğeler hiç oluşmaz.
    if (!AppConstants.deviceSessions) {
      expect(find.text('Karekodla Web Girişi'), findsNothing);
    }
  });

  testWidgets('geri bildirim öğesi rota değiştirmeden diyalog açar', (
    tester,
  ) async {
    // Dar/kısa ekranda (320x420) diyalog çekmeceden taşmadan açılır.
    await pumpDrawer(tester, current: '/products');
    await openDrawer(tester);
    await reveal(tester, find.text('Geri Bildirim Notu'));
    await tester.tap(find.text('Geri Bildirim Notu'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(location(), '/products');
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byKey(const ValueKey('feedback_save')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Geri Bildirim Notu'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('çıkış öğesi kaydırmadan görünür ve en az 48dp yüksekliktedir', (
    tester,
  ) async {
    await pumpDrawer(tester);
    await openDrawer(tester);
    final logout = find.widgetWithText(ListTile, 'Çıkış Yap');
    expect(logout, findsOneWidget);
    final rect = tester.getRect(logout);
    expect(rect.bottom, lessThanOrEqualTo(420));
    expect(rect.height, greaterThanOrEqualTo(48));
  });

  testWidgets('menü öğelerinin dokunma alanı en az 48dp', (tester) async {
    await pumpDrawer(tester);
    await openDrawer(tester);
    for (final (label, _) in alwaysVisible) {
      await reveal(tester, find.text(label));
      final tile = find.widgetWithText(ListTile, label);
      expect(
        tester.getSize(tile).height,
        greaterThanOrEqualTo(48),
        reason: label,
      );
    }
  });

  testWidgets('Servis yetkilisi yalnız kendi bölümlerini görür', (
    tester,
  ) async {
    await pumpDrawer(
      tester,
      size: const Size(400, 1400),
      current: '/servis',
      user: _person(['service'], start: 'service'),
    );
    await openDrawer(tester);
    for (final label in [
      'Ana Sayfa',
      'Servis Talepleri',
      'Servis Formları',
      'Firmalar',
      'Profilim',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Yetkisiz bölüm gri/pasif de değil: hiç yok.
    for (final hidden in [
      'SATIŞ',
      'MUHASEBE',
      'YÖNETİM',
      'Teklifler',
      'Projeler',
      'Ürünler',
      'Muhasebe',
      'Faturalar',
      'Belgeler',
      'Kullanıcılar ve Yetkiler',
      'Yedek & Sistem',
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    await tester.tap(find.text('Ana Sayfa'));
    await tester.pumpAndSettle();
    expect(location(), '/servis');
  });

  testWidgets('Muhasebe servis formlarını görür, teklif/yönetim görmez', (
    tester,
  ) async {
    await pumpDrawer(
      tester,
      size: const Size(400, 1400),
      current: '/muhasebe',
      user: _person(['accounting'], start: 'accounting'),
    );
    await openDrawer(tester);
    for (final label in [
      'Muhasebe',
      'Faturalar',
      'Belgeler',
      'Ürünler',
      'Servis Formları',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    for (final hidden in [
      'Servis Talepleri',
      'Teklifler',
      'Kullanıcılar ve Yetkiler',
      'YÖNETİM',
      'SATIŞ',
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
  });

  testWidgets('iki yetkili kişide açılış alanının grubu önce gelir', (
    tester,
  ) async {
    await pumpDrawer(
      tester,
      size: const Size(400, 1400),
      current: '/satis',
      user: _person(['sales', 'service'], start: 'sales'),
    );
    await openDrawer(tester);
    final sales = tester.getTopLeft(find.text('SATIŞ')).dy;
    final service = tester.getTopLeft(find.text('SERVİS')).dy;
    expect(sales, lessThan(service));
    expect(find.text('MUHASEBE'), findsNothing);
  });

  testWidgets('geniş yazı ölçeğinde de taşma olmadan erişilir', (tester) async {
    await pumpDrawer(tester, size: const Size(300, 480), textScale: 1.6);
    await openDrawer(tester);
    await reveal(tester, find.text('Fiyat Karşılaştırma'));
    await tester.tap(find.text('Fiyat Karşılaştırma'));
    await tester.pumpAndSettle();
    expect(location(), '/quotes/compare');
    expect(tester.takeException(), isNull);
  });
}
