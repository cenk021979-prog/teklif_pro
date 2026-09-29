import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:teklif_pro/screens/widgets/app_bar.dart';

/// TP-019A: panel dışındaki her form ve detay ekranı ortak üst çubuğu
/// kullanır (Geri · üst liste · başlık · Ana Panel). Kullanıcı hiçbir formda
/// "buraya girdim, çıkamıyorum" durumuna düşmemeli.
void main() {
  Future<GoRouter> pumpBar(
    WidgetTester tester, {
    required double width,
    Future<bool> Function()? confirmLeave,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/visits/new',
      routes: [
        GoRoute(
          path: '/panel',
          builder: (_, _) => const Scaffold(body: Text('PANEL')),
        ),
        GoRoute(
          path: '/visits',
          builder: (_, _) => const Scaffold(body: Text('SERVIS_LISTESI')),
        ),
        GoRoute(
          path: '/visits/new',
          builder: (_, _) => Scaffold(
            appBar: AppOperationAppBar(
              title: 'Yeni Servis Formu',
              parentTitle: 'Servisler',
              parentRoute: '/visits',
              confirmLeave: confirmLeave,
            ),
            body: const Text('FORM'),
          ),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('geniş pencere: geri, üst liste ve Ana Panel görünür', (
    tester,
  ) async {
    await pumpBar(tester, width: 1200);
    expect(find.byTooltip('Geri (Servisler)'), findsOneWidget);
    expect(find.text('Servisler'), findsOneWidget);
    expect(find.text('Ana Panel'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('app_bar_home')));
    await tester.pumpAndSettle();
    expect(find.text('PANEL'), findsOneWidget);
  });

  testWidgets('dar pencere: ev ikonu yine görünür ve panele götürür', (
    tester,
  ) async {
    await pumpBar(tester, width: 480);
    expect(find.text('Ana Panel'), findsNothing);
    expect(find.byTooltip('Ana Panel'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('app_bar_home')));
    await tester.pumpAndSettle();
    expect(find.text('PANEL'), findsOneWidget);
  });

  testWidgets('go ile açılmış formda geri, üst listeye döner', (tester) async {
    await pumpBar(tester, width: 1200);
    await tester.tap(find.byTooltip('Geri (Servisler)'));
    await tester.pumpAndSettle();
    expect(find.text('SERVIS_LISTESI'), findsOneWidget);
  });

  testWidgets('confirmLeave false dönerse ev ikonu da formda bırakır', (
    tester,
  ) async {
    await pumpBar(tester, width: 480, confirmLeave: () async => false);
    await tester.tap(find.byKey(const ValueKey('app_bar_home')));
    await tester.pumpAndSettle();
    expect(find.text('FORM'), findsOneWidget);
  });

  test('form ve detay ekranları düz AppBar kullanmaz', () {
    // PDF önizlemeleri Navigator ile üstte açılır ve kendi geri okunu alır;
    // cihaz/bildirim ekranları ayar sayfasıdır. Bunlar dışındaki her form ve
    // detay ekranı ortak üst çubuğu kullanmalı.
    const screens = [
      'lib/screens/visits/visit_form_screen.dart',
      'lib/screens/visits/visit_detail_screen.dart',
      'lib/screens/service_requests/service_request_form_screen.dart',
      'lib/screens/service_requests/service_request_detail_screen.dart',
      'lib/screens/invoices/invoice_form_screen.dart',
      'lib/screens/invoices/invoice_detail_screen.dart',
      'lib/screens/products/product_detail_screen.dart',
      'lib/screens/quotes/quote_detail_screen.dart',
      'lib/screens/quotes/quote_form_screen.dart',
      'lib/screens/customers/customer_form_screen.dart',
      'lib/screens/customers/customer_detail_screen.dart',
      'lib/screens/products/product_form_screen.dart',
      'lib/screens/accounting/accounting_screen.dart',
    ];
    for (final path in screens) {
      final source = File(path).readAsStringSync();
      expect(
        RegExp(r'appBar:\s*(const\s+)?AppBar\(').hasMatch(source),
        isFalse,
        reason: '$path düz AppBar kullanıyor',
      );
      expect(source, contains('AppOperationAppBar('), reason: path);
    }
  });
}
