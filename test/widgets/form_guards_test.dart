import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/app_theme.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/invoice.dart';
import 'package:teklif_pro/models/service_request.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/invoice_provider.dart';
import 'package:teklif_pro/providers/service_request_provider.dart';
import 'package:teklif_pro/screens/invoices/invoice_form_screen.dart';
import 'package:teklif_pro/screens/service_requests/service_request_form_screen.dart';

class _Customers extends CustomerProvider {
  @override
  List<Customer> get items => const [Customer(id: 1, fullName: 'Anka Yapı')];

  @override
  Future<void> load() async {}
}

class _Invoices extends InvoiceProvider {
  @override
  List<Invoice> get items => const [];

  @override
  Future<void> load() async {}
}

class _Requests extends ServiceRequestProvider {
  @override
  List<ServiceRequest> get items => const [];

  @override
  Future<void> load() async {}
}

/// TP-020F: fatura ve servis talebi formlarında kaydedilmemiş değişiklik
/// koruması (teklif/servis formu ile aynı desen).
void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  Future<void> pump(
    WidgetTester tester, {
    required String list,
    required String form,
    required Widget screen,
  }) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: form,
      routes: [
        GoRoute(
          path: list,
          builder: (_, _) => const Scaffold(body: Text('LISTE')),
        ),
        GoRoute(path: form, builder: (_, _) => screen),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CustomerProvider>(create: (_) => _Customers()),
          ChangeNotifierProvider<InvoiceProvider>(create: (_) => _Invoices()),
          ChangeNotifierProvider<ServiceRequestProvider>(
            create: (_) => _Requests(),
          ),
        ],
        child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await tester.pumpAndSettle();
  }

  for (final (name, list, form, screen, prefix, parent) in [
    (
      'fatura',
      '/invoices',
      '/invoices/new',
      const InvoiceFormScreen(),
      'invoice',
      'Faturalar',
    ),
    (
      'servis talebi',
      '/service-requests',
      '/service-requests/new',
      const ServiceRequestFormScreen(),
      'service_request',
      'Servis Talepleri',
    ),
  ]) {
    testWidgets('$name: değişiklik yoksa sormadan çıkar', (tester) async {
      await pump(tester, list: list, form: form, screen: screen);
      await tester.tap(find.byTooltip('Geri ($parent)'));
      await tester.pumpAndSettle();
      expect(find.text('Kaydedilmemiş değişiklikler'), findsNothing);
      expect(find.text('LISTE'), findsOneWidget);
    });

    testWidgets('$name: yazı girilince geri ve üst bağlantı önce sorar', (
      tester,
    ) async {
      await pump(tester, list: list, form: form, screen: screen);
      await tester.enterText(find.byType(TextFormField).first, 'Yarım kayıt');
      await tester.pump();

      await systemBack(tester);
      expect(find.text('Kaydedilmemiş değişiklikler'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('${prefix}_leave_stay')));
      await tester.pumpAndSettle();
      expect(find.text('LISTE'), findsNothing);

      await tester.tap(find.text(parent));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('${prefix}_leave_discard')));
      await tester.pumpAndSettle();
      expect(find.text('LISTE'), findsOneWidget);
    });
  }
}
