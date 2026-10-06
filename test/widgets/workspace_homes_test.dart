import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/api_client.dart';
import 'package:teklif_pro/models/user.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/quote_provider.dart';
import 'package:teklif_pro/providers/service_request_provider.dart';
import 'package:teklif_pro/providers/visit_provider.dart';
import 'package:teklif_pro/screens/workspaces/accounting_home_screen.dart';
import 'package:teklif_pro/screens/workspaces/admin_home_screen.dart';
import 'package:teklif_pro/screens/workspaces/profile_screen.dart';
import 'package:teklif_pro/screens/workspaces/sales_home_screen.dart';
import 'package:teklif_pro/screens/workspaces/service_home_screen.dart';
import 'package:teklif_pro/screens/workspaces/users_screen.dart';

/// Oturumdaki kişi sabit; açılış ekranı değişikliği sunucu yanıtıyla gelir.
class _SignedIn extends AuthProvider {
  User? signedIn;

  _SignedIn(this.signedIn);

  @override
  User? get user => signedIn;

  @override
  Future<void> setStartScreen(String startScreen) async {
    final res = await ApiClient.instance.put(
      '/auth/me/start-screen',
      data: {'start_screen': startScreen},
    );
    signedIn = User.fromJson(Map<String, dynamic>.from(res.data as Map));
    notifyListeners();
  }

  @override
  Future<void> refreshUser() async {}
}

User _person(int id, List<String> roles, {String? start}) => User(
  id: id,
  email: 'kisi$id@local.test',
  fullName: 'Ahmet Usta',
  username: 'kisi$id',
  roles: roles,
  startScreen: start,
  homes: roles.contains('admin')
      ? const ['admin', 'service', 'sales', 'accounting']
      : [
          for (final h in ['service', 'sales', 'accounting'])
            if (roles.contains(h)) h,
        ],
);

String _todayAt(int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour).toIso8601String();
}

Map<String, dynamic> _visit(
  int id, {
  required int technician,
  required String date,
  String status = 'scheduled',
}) => {
  'id': id,
  'customer_id': 1,
  'service_code': 'SRV-$id',
  'scheduled_date': date,
  'status': status,
  'customer_company_name': 'Gude Teknoloji Ltd',
  'technician_user_id': technician,
  'labor_amount_usd': 0,
  'labor_amount': 0,
  'vat_rate': 20,
  'material_total_usd': 0,
  'material_total': 0,
  'vat_total_usd': 0,
  'vat_total': 0,
  'grand_total_usd': 0,
  'grand_total': 0,
  'created_at': date,
  'items': const [],
};

Map<String, dynamic> _quote(
  int id,
  String status, {
  int revision = 0,
  int? root,
}) => {
  'id': id,
  'customer_id': 1,
  'quote_code': 'TEK-$id',
  'title': 'Teklif $id',
  'customer_company_name': 'Gude Teknoloji Ltd',
  'revision_number': revision,
  'root_quote_id': root,
  'subtotal_usd': 0,
  'subtotal': 0,
  'vat_total_usd': 0,
  'vat_total': 0,
  'total_amount_usd': 0,
  'total_amount': 0,
  'status': status,
  'created_at': '2026-10-0${id % 9 + 1}T10:00:00Z',
  'items': const [],
};

/// Sahte sunucu: yol → yanıt. Yolu tanımlı olmayan istek 403 döner (yetkisiz
/// bölümü istemek ekranda hataya dönüşmemeli).
class _FakeApi {
  final Map<String, Object? Function(RequestOptions)> routes;
  final List<RequestOptions> requests = [];

  _FakeApi(this.routes);

  void install() {
    final interceptor = InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options);
        final key = '${options.method} ${options.path}';
        final reply = routes[key];
        if (reply == null) {
          handler.reject(
            DioException(
              requestOptions: options,
              response: Response(
                requestOptions: options,
                statusCode: 403,
                data: {'detail': 'Bu bölüm için yetkiniz yok.'},
              ),
              type: DioExceptionType.badResponse,
            ),
          );
          return;
        }
        final data = reply(options);
        if (data is DioException) {
          handler.reject(data);
          return;
        }
        handler.resolve(
          Response(requestOptions: options, statusCode: 200, data: data),
        );
      },
    );
    ApiClient.instance.interceptors.add(interceptor);
    addTearDown(() => ApiClient.instance.interceptors.remove(interceptor));
  }
}

const _customers = [
  {'id': 1, 'full_name': 'Gude Teknoloji Ltd'},
  {'id': 2, 'full_name': 'Deniz Otel'},
];

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  late GoRouter router;

  Future<_SignedIn> pump(
    WidgetTester tester,
    Widget screen,
    User user, {
    String route = '/ekran',
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final auth = _SignedIn(user);
    router = GoRouter(
      initialLocation: route,
      routes: [
        GoRoute(path: route, builder: (_, _) => screen),
        GoRoute(
          path: '/:a',
          builder: (_, s) => Text('HEDEF ${s.uri}'),
          routes: [
            GoRoute(path: ':b', builder: (_, s) => Text('HEDEF ${s.uri}')),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(create: (_) => CustomerProvider()),
          ChangeNotifierProvider(create: (_) => ServiceRequestProvider()),
          ChangeNotifierProvider(create: (_) => VisitProvider()),
          ChangeNotifierProvider(create: (_) => QuoteProvider()),
          ChangeNotifierProvider(create: (_) => ProductProvider()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  String location() => router.routerDelegate.currentConfiguration.uri.path;

  testWidgets('Servis: açık talepler, yalnız kendi bugünkü ve son servisleri', (
    tester,
  ) async {
    _FakeApi({
      'GET /customers/': (_) => _customers,
      'GET /service-requests/': (_) => [
        {
          'id': 5,
          'customer_id': 2,
          'title': 'Kamera görüntü yok',
          'status': 'new',
          'created_at': '2026-10-05T09:00:00Z',
        },
        {
          'id': 6,
          'customer_id': 1,
          'title': 'Kapanmış talep',
          'status': 'completed',
          'created_at': '2026-10-04T09:00:00Z',
        },
      ],
      'GET /visits/': (_) => [
        _visit(1, technician: 7, date: _todayAt(10)),
        _visit(2, technician: 8, date: _todayAt(11)),
        _visit(
          3,
          technician: 7,
          date: '2026-10-01T10:00:00',
          status: 'completed',
        ),
        _visit(
          4,
          technician: 8,
          date: '2026-10-02T10:00:00',
          status: 'completed',
        ),
      ],
    }).install();

    await pump(
      tester,
      const ServiceHomeScreen(),
      _person(7, ['service'], start: 'service'),
    );

    expect(find.text('Yeni Servis Formu'), findsOneWidget);
    expect(find.text('Açık Servis Talepleri (1)'), findsOneWidget);
    expect(find.text('Kamera görüntü yok'), findsOneWidget);
    expect(find.text('Kapanmış talep'), findsNothing);
    // Başka teknisyenin servisi görünmez.
    expect(find.textContaining('SRV-1'), findsOneWidget);
    expect(find.textContaining('SRV-3'), findsOneWidget);
    expect(find.textContaining('SRV-2'), findsNothing);
    expect(find.textContaining('SRV-4'), findsNothing);
    // Teklif/muhasebe düğmesi hiç yok.
    expect(find.textContaining('Teklif'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('workspace_customer_search')),
      'deniz',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deniz Otel').last);
    await tester.pumpAndSettle();
    expect(location(), '/customers/2');
  });

  testWidgets('Servis: Yeni Servis Formu forma gider', (tester) async {
    _FakeApi({
      'GET /customers/': (_) => const [],
      'GET /service-requests/': (_) => const [],
      'GET /visits/': (_) => const [],
    }).install();
    await pump(tester, const ServiceHomeScreen(), _person(7, ['service']));
    expect(find.text('Açık servis talebi yok.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('service_home_new_visit')));
    await tester.pumpAndSettle();
    expect(location(), '/visits/new');
  });

  testWidgets('Satış: bekleyen/onaylanan sayıları, eski revizyon sayılmaz', (
    tester,
  ) async {
    _FakeApi({
      'GET /customers/': (_) => _customers,
      'GET /quotes/': (_) => [
        _quote(1, 'sent'),
        _quote(2, 'sent', revision: 1, root: 1),
        _quote(3, 'accepted'),
        _quote(4, 'draft'),
        _quote(5, 'rejected'),
      ],
    }).install();
    await pump(tester, const SalesHomeScreen(), _person(3, ['sales']));

    String count(String key) => (tester.widget<Text>(
      find
          .descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Text),
          )
          .first,
    )).data!;
    // TEK-1 eski revizyon (TEK-2 onu geçti): bekleyen = TEK-2 + TEK-4.
    expect(count('sales_home_pending_count'), '2');
    expect(count('sales_home_accepted_count'), '1');
    expect(find.text('Yeni Servis Formu'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('sales_home_new_quote')));
    await tester.pumpAndSettle();
    expect(location(), '/quotes/new');
  });

  testWidgets('Muhasebe: oluşturma düğmesi yok; alınamayan liste "—" olur', (
    tester,
  ) async {
    _FakeApi({
      'GET /accounting/services': (_) => [
        {
          'visit_id': 11,
          'service_code': 'SRV-11',
          'customer_name': 'Deniz Otel',
          'charge_type': 'paid',
          'grand_total': 4550,
          'approval': null,
        },
        {
          'visit_id': 12,
          'service_code': 'SRV-12',
          'customer_name': 'Gude Teknoloji Ltd',
          'charge_type': 'paid',
          'grand_total': 2500,
          'approval': {'amount': 2500, 'currency': 'TRY'},
        },
      ],
      // balances yok → 403 → "—"
      'GET /documents/drafts': (_) => [
        {
          'id': 3,
          'source_kind': 'pdf',
          'status': 'draft',
          'supplier_name': 'Tedarikçi A.Ş.',
          'invoice_number': 'ABC2026000001',
          'grand_total': '1200.00',
          'currency': 'TRY',
          'flag_count': 2,
          'created_at': '2026-10-06T08:00:00Z',
        },
      ],
      'GET /products/': (_) => const [],
    }).install();
    await pump(
      tester,
      const AccountingHomeScreen(),
      _person(4, ['accounting']),
    );

    expect(find.text('Deniz Otel'), findsOneWidget);
    expect(find.textContaining('SRV-12'), findsNothing);
    expect(find.text('Tedarikçi A.Ş.'), findsOneWidget);
    expect(find.textContaining('2 uyarı'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('Cari listesi alınamadı.'), findsOneWidget);
    for (final create in ['Yeni Servis Formu', 'Yeni Teklif', 'Yeni Form']) {
      expect(find.text(create), findsNothing, reason: create);
    }
    await tester.tap(find.text('Deniz Otel'));
    await tester.pumpAndSettle();
    expect(location(), '/visits/11');
  });

  testWidgets('Yönetici: sakin özet ve kullanıcı/ayar bağlantıları', (
    tester,
  ) async {
    _FakeApi({
      'GET /quotes/': (_) => [_quote(1, 'sent'), _quote(2, 'accepted')],
      'GET /service-requests/': (_) => [
        {
          'id': 5,
          'customer_id': 2,
          'title': 'Arıza',
          'status': 'in_progress',
          'created_at': '2026-10-05T09:00:00Z',
        },
      ],
      'GET /visits/': (_) => [
        _visit(1, technician: 7, date: _todayAt(10)),
        _visit(2, technician: 8, date: _todayAt(15)),
      ],
      'GET /documents/drafts': (_) => const [],
    }).install();
    await pump(
      tester,
      const AdminHomeScreen(),
      _person(1, ['admin'], start: 'admin'),
    );

    expect(find.text('1 bekleyen · 1 onaylanan teklif'), findsOneWidget);
    expect(find.textContaining('1 açık talep'), findsOneWidget);
    expect(find.textContaining('SRV'), findsNothing); // satırlar müşteri adıyla
    expect(find.text('Gude Teknoloji Ltd'), findsNWidgets(2));
    await tester.tap(find.text('Kullanıcılar ve Yetkiler'));
    await tester.pumpAndSettle();
    expect(location(), '/kullanicilar');
  });

  testWidgets('Profilim: yalnız verilen yetkiler; açılış ekranı kaydedilir', (
    tester,
  ) async {
    final api = _FakeApi({
      'PUT /auth/me/start-screen': (o) => {
        'id': 9,
        'email': 'kisi9@local.test',
        'full_name': 'Ahmet Usta',
        'roles': ['sales', 'service'],
        'start_screen': (o.data as Map)['start_screen'],
        'homes': ['service', 'sales'],
      },
    })..install();
    final auth = await pump(
      tester,
      const ProfileScreen(),
      _person(9, ['sales', 'service'], start: 'service'),
    );

    expect(find.byKey(const ValueKey('profile_role_sales')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_role_service')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_role_accounting')), findsNothing);
    expect(find.byKey(const ValueKey('profile_home_accounting')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('profile_home_sales')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('profile_save_start')));
    await tester.pumpAndSettle();
    expect(api.requests.last.data, {'start_screen': 'sales'});
    expect(auth.user!.startScreen, 'sales');
    expect(find.text('Başlangıç ekranı: Satış'), findsOneWidget);
  });

  testWidgets(
    'Kullanıcılar: yetki çipi PATCH gönderir; sunucu reddi gösterilir',
    (tester) async {
      Map<String, dynamic> row(int id, List<String> roles) => {
        'id': id,
        'username': 'kisi$id',
        'email': 'kisi$id@local.test',
        'full_name': 'Kişi $id',
        'is_active': true,
        'roles': roles,
        'start_screen': null,
      };
      final api = _FakeApi({
        'GET /users': (_) => [
          row(1, ['admin']),
          row(2, ['service']),
        ],
        'PATCH /users/2': (o) => row(2, [
          for (final r in (o.data as Map)['roles'] as List) r as String,
        ]),
        'PATCH /users/1': (o) => DioException(
          requestOptions: o,
          response: Response(
            requestOptions: o,
            statusCode: 409,
            data: {'detail': 'Son etkin Yönetici kaldırılamaz.'},
          ),
          type: DioExceptionType.badResponse,
        ),
      })..install();
      await pump(tester, const UsersScreen(), _person(1, ['admin']));

      await tester.tap(find.byKey(const ValueKey('users_role_2_sales')));
      await tester.pumpAndSettle();
      expect(api.requests.last.method, 'PATCH');
      expect(api.requests.last.data, {
        'roles': ['sales', 'service'],
      });
      final chip = tester.widget<FilterChip>(
        find.byKey(const ValueKey('users_role_2_sales')),
      );
      expect(chip.selected, isTrue);

      await tester.tap(find.byKey(const ValueKey('users_role_1_admin')));
      await tester.pumpAndSettle();
      expect(find.text('Son etkin Yönetici kaldırılamaz.'), findsOneWidget);
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(const ValueKey('users_role_1_admin')),
            )
            .selected,
        isTrue,
      );
    },
  );
}
