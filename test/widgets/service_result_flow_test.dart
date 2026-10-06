import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/api_client.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/service_request.dart';
import 'package:teklif_pro/models/user.dart';
import 'package:teklif_pro/models/visit.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/visit_provider.dart';
import 'package:teklif_pro/screens/visits/service_form_screen.dart';
import 'package:teklif_pro/screens/visits/widgets/service_chain_widgets.dart';
import 'package:teklif_pro/screens/visits/widgets/service_photo_picker.dart';
import 'package:teklif_pro/services/service_chain_service.dart';
import 'package:teklif_pro/services/service_photo_service.dart';
import 'package:teklif_pro/services/user_admin_service.dart';

/// Karar kaydı 2026-10-06: servis sonucu, takip talebi zinciri, kilitli
/// katalog fiyatı, katalog dışı kalem (TL/USD/EUR, birim, iskonto), servis
/// her zaman TL ("20 USD → 800 TL" notu).

class _SignedIn extends AuthProvider {
  @override
  User? get user => User(
    id: 7,
    email: 'ahmet@local.test',
    fullName: 'Ahmet Usta',
    roles: const ['service'],
    homes: const ['service'],
  );
}

class _FakeUsers extends UserAdminService {
  @override
  Future<List<Technician>> technicians() async => const [
    Technician(id: 7, fullName: 'Ahmet Usta'),
    Technician(id: 8, fullName: 'Mehmet Usta'),
  ];
}

class _NoPhotos extends ServicePhotoService {
  @override
  Future<List<ServicePhoto>> list(int visitId) async => [];
}

class _NoPicker implements ServicePhotoPicker {
  @override
  bool get supportsCamera => false;

  @override
  Future<List<PickedPhoto>> pick({required bool camera}) async => const [];
}

Map<String, dynamic> _product(int id, String name, double price) => {
  'id': id,
  'name': name,
  'sku': 'SKU-$id',
  'product_type': 'inventory',
  'unit': 'Adet',
  'list_price': price,
  'service_price_usd': 0,
  'site_price_usd': 0,
  'price_currency': 'TRY',
  'vat_rate': 20,
  'track_inventory': false,
  'stock_quantity': 0,
  'reorder_level': 0,
  'is_service_material': true,
  'is_active': true,
  'created_at': '2026-10-01T00:00:00Z',
  'updated_at': '2026-10-01T00:00:00Z',
};

Map<String, dynamic> _visitJson(
  int id, {
  String? result,
  int? requestId,
  String date = '2026-10-05T10:00:00Z',
  String? notes,
}) => {
  'id': id,
  'customer_id': 1,
  'service_request_id': requestId,
  'service_code': 'SRV-$id',
  'scheduled_date': date,
  'actual_date': date,
  'status': 'completed',
  'technician_name': 'Ahmet Usta',
  'technician_notes': notes,
  'service_result': result,
  'labor_amount_usd': 0,
  'labor_amount': 2500,
  'vat_rate': 20,
  'material_total_usd': 0,
  'material_total': 0,
  'vat_total_usd': 0,
  'vat_total': 500,
  'grand_total_usd': 0,
  'grand_total': 3000,
  'created_at': date,
  'pricing_version': 2,
  'items': const [],
};

Map<String, dynamic> _requestJson(
  int id, {
  int? followUpOf,
  String status = 'new',
  String? parts,
  int? assignee,
  String? reason,
}) => {
  'id': id,
  'customer_id': 1,
  'title': 'Takip $id',
  'description': reason,
  'status': status,
  'priority': 'normal',
  'created_at': '2026-10-05T11:00:00Z',
  'follow_up_of_visit_id': followUpOf,
  'needed_parts': parts,
  'assigned_user_id': assignee,
};

/// (yöntem yol) → yanıt; tanımsız istek boş liste döner.
List<RequestOptions> _fakeApi(
  Map<String, Object? Function(RequestOptions)> routes,
) {
  final requests = <RequestOptions>[];
  final interceptor = InterceptorsWrapper(
    onRequest: (options, handler) {
      requests.add(options);
      final reply = routes['${options.method} ${options.path}'];
      handler.resolve(
        Response(
          requestOptions: options,
          statusCode: 200,
          data: reply == null ? <Object>[] : reply(options),
        ),
      );
    },
  );
  ApiClient.instance.interceptors.add(interceptor);
  addTearDown(() => ApiClient.instance.interceptors.remove(interceptor));
  return requests;
}

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
  });

  Map<String, dynamic>? posted;

  Map<String, Object? Function(RequestOptions)> formRoutes() => {
    'GET /customers/': (_) => [
      {'id': 1, 'company_name': 'Test Firma', 'is_active': true},
    ],
    'GET /products/': (_) => [_product(10, '12V adaptör', 250)],
    'GET /settings/service': (_) => {'standard_fee_try': 2500},
    'GET /exchange-rates/usd-try': (_) => {
      'base_currency': 'USD',
      'quote_currency': 'TRY',
      'rate': 40,
      'rate_date': '2026-10-06T00:00:00Z',
      'source': 'TCMB',
    },
    'POST /visits/': (o) {
      posted = Map<String, dynamic>.from(o.data as Map);
      return _visitJson(77, result: posted!['service_result'] as String?);
    },
  };

  late GoRouter router;

  Future<void> pumpForm(
    WidgetTester tester, {
    String location = '/visits/new',
    Map<String, Object? Function(RequestOptions)> extra = const {},
  }) async {
    tester.view.physicalSize = const Size(420, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    posted = null;
    _fakeApi({...formRoutes(), ...extra});
    router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/visits/new',
          builder: (_, s) => ServiceFormScreen(
            serviceRequestId: int.tryParse(
              s.uri.queryParameters['request'] ?? '',
            ),
            photoPicker: _NoPicker(),
            photoService: _NoPhotos(),
            userService: _FakeUsers(),
          ),
        ),
        GoRoute(
          path: '/visits/:id',
          builder: (_, s) => Text('DETAY ${s.pathParameters['id']}'),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _SignedIn()),
          ChangeNotifierProvider(create: (_) => CustomerProvider()),
          ChangeNotifierProvider(create: (_) => ProductProvider()),
          ChangeNotifierProvider(create: (_) => VisitProvider()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final target = find.byKey(ValueKey(key));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> chooseCustomer(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const ValueKey('quote_customer_field')),
      'Test',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Firma').last);
    await tester.pumpAndSettle();
  }

  testWidgets('parça gerekli: servis kapanır, takip talebi başka teknisyene '
      'atanarak aynı kayıtta açılır', (tester) async {
    await pumpForm(tester);
    await chooseCustomer(tester);

    await tapKey(tester, 'service_form_result_done');
    expect(
      find.byKey(const ValueKey('service_form_follow_up_section')),
      findsNothing,
    );
    await tapKey(tester, 'service_form_result_parts_needed');
    expect(
      find.byKey(const ValueKey('service_form_follow_up_section')),
      findsOneWidget,
    );
    await tapKey(tester, 'service_form_follow_up_toggle');
    // Varsayılan: servisi kapatan kişi.
    expect(
      tester
          .widget<DropdownButton<int?>>(
            find.byKey(const ValueKey('service_form_follow_up_technician')),
          )
          .value,
      7,
    );
    await tapKey(tester, 'service_form_follow_up_technician');
    await tester.tap(find.text('Mehmet Usta').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('service_form_follow_up_reason')),
      'Adaptör yanmış',
    );
    await tester.enterText(
      find.byKey(const ValueKey('service_form_follow_up_parts')),
      '12V 2A adaptör',
    );
    await tester.pumpAndSettle();

    await tapKey(tester, 'service_form_save');
    expect(posted, isNotNull);
    expect(posted!['service_result'], 'parts_needed');
    expect(posted!['follow_up'], {
      'reason': 'Adaptör yanmış',
      'needed_parts': '12V 2A adaptör',
      'assigned_user_id': 8,
    });
    expect(find.text('DETAY 77'), findsOneWidget);
  });

  testWidgets('"Diğer" açıklama ister; takip anahtarı kapalıysa talep gitmez', (
    tester,
  ) async {
    await pumpForm(tester);
    await chooseCustomer(tester);
    await tapKey(tester, 'service_form_result_other');
    await tapKey(tester, 'service_form_save');
    expect(posted, isNull);
    expect(find.text('Açıklama yazın'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('service_form_result_note')),
      'Kapı kilitli',
    );
    await tester.pumpAndSettle();
    await tapKey(tester, 'service_form_save');
    expect(posted!['service_result'], 'other');
    expect(posted!['result_note'], 'Kapı kilitli');
    expect(posted!.containsKey('follow_up'), isFalse);
  });

  testWidgets('katalog fiyatı kilitli; katalog dışı USD kalem birim ve '
      'iskontoyla TL\'ye çevrilir ve düzenlenebilir', (tester) async {
    await pumpForm(tester);
    await chooseCustomer(tester);

    await tapKey(tester, 'service_form_add_material');
    await tester.tap(find.byKey(const ValueKey('service_material_10')));
    await tester.pumpAndSettle();
    // Katalog satırı dokunulabilir fiyat değil, kilit simgeli not.
    final locked = find.byKey(const ValueKey('service_form_material_price'));
    expect(
      find.descendant(of: locked, matching: find.byIcon(Icons.lock_outline)),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: locked, matching: find.byType(InkWell)),
      findsNothing,
    );

    await tapKey(tester, 'service_form_add_material');
    await tester.tap(find.byKey(const ValueKey('service_material_manual')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('off_catalog_name')),
      'Montaj aparatı',
    );
    await tester.enterText(find.byKey(const ValueKey('off_catalog_qty')), '2');
    await tester.enterText(
      find.byKey(const ValueKey('off_catalog_unit')),
      'takım',
    );
    await tester.tap(find.text('USD'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('off_catalog_price')),
      '20',
    );
    await tester.enterText(
      find.byKey(const ValueKey('off_catalog_discount')),
      '10',
    );
    await tester.tap(find.byKey(const ValueKey('off_catalog_save')));
    await tester.pumpAndSettle();

    // Servis her zaman TL: kalem notu kur karşılığını gösterir.
    expect(find.text('20 USD / takım → 800 TL · %10 iskonto'), findsOneWidget);

    // Katalog dışı kalem her alanıyla düzenlenir.
    await tester.tap(find.text('20 USD / takım → 800 TL · %10 iskonto'));
    await tester.pumpAndSettle();
    expect(find.text('Katalog dışı malzemeyi düzenle'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('off_catalog_price')),
      '25',
    );
    await tester.tap(find.byKey(const ValueKey('off_catalog_save')));
    await tester.pumpAndSettle();
    expect(
      find.text('25 USD / takım → 1.000 TL · %10 iskonto'),
      findsOneWidget,
    );

    await tapKey(tester, 'service_form_result_done');
    await tapKey(tester, 'service_form_save');
    final items = (posted!['items'] as List).cast<Map>();
    expect(items.first['product_id'], 10);
    expect(items.last, {
      'material_name': 'Montaj aparatı',
      'quantity': 2.0,
      'price_currency': 'USD',
      'unit_list_price': 25.0,
      'discount_rate': 10.0,
      'unit': 'takım',
    });
    expect(posted!['exchange_rate'], 40);
  });

  testWidgets(
    'talepten açılan form müşteriyi talepten alır ve talebe bağlanır',
    (tester) async {
      await pumpForm(
        tester,
        location: '/visits/new?request=5',
        extra: {
          'GET /service-requests/5': (_) => {
            ..._requestJson(5, followUpOf: 3, parts: 'Adaptör'),
            'title': 'Takip: SRV-3 · Parça gerekli',
          },
        },
      );
      expect(find.text('Talep: Takip: SRV-3 · Parça gerekli'), findsOneWidget);
      await tapKey(tester, 'service_form_result_done');
      await tapKey(tester, 'service_form_save');
      expect(posted!['customer_id'], 1);
      expect(posted!['service_request_id'], 5);
    },
  );

  group('zincir kartları', () {
    Future<void> pumpCard(WidgetTester tester, Widget card) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      router = GoRouter(
        initialLocation: '/kart',
        routes: [
          GoRoute(
            path: '/kart',
            builder: (_, _) =>
                Scaffold(body: SingleChildScrollView(child: card)),
          ),
          GoRoute(path: '/:a/:b', builder: (_, s) => Text('HEDEF ${s.uri}')),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
    }

    testWidgets('servis detayı: sonuç, açılan takipler ve sonradan takip', (
      tester,
    ) async {
      final requests = _fakeApi({
        'GET /service-requests/': (_) => [
          _requestJson(9, followUpOf: 3, parts: '12V adaptör'),
        ],
        'POST /visits/3/follow-up': (o) => _requestJson(10, followUpOf: 3),
      });
      await pumpCard(
        tester,
        VisitResultCard(
          visit: ServiceVisit.fromJson(_visitJson(3, result: 'parts_needed')),
          canWrite: true,
          canReadRequests: true,
          currentUserId: 7,
          chain: ServiceChainService(),
          users: _FakeUsers(),
        ),
      );
      expect(find.text('Parça gerekli'), findsOneWidget);
      expect(find.textContaining('Parça: 12V adaptör'), findsOneWidget);
      expect(requests.first.queryParameters, {'follow_up_of_visit_id': 3});

      await tester.tap(find.byKey(const ValueKey('visit_create_follow_up')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('follow_up_dialog_reason')),
        'Müşteri yeniden aradı',
      );
      await tester.tap(find.byKey(const ValueKey('follow_up_dialog_save')));
      await tester.pumpAndSettle();
      final post = requests.firstWhere((r) => r.method == 'POST');
      expect(post.data, {
        'reason': 'Müşteri yeniden aradı',
        'assigned_user_id': 7,
      });
      expect(find.text('Takip talebi açıldı'), findsOneWidget);
    });

    testWidgets('muhasebe: sonuç görünür, talep listesi ve takip düğmesi yok', (
      tester,
    ) async {
      final requests = _fakeApi({});
      await pumpCard(
        tester,
        VisitResultCard(
          visit: ServiceVisit.fromJson(_visitJson(3, result: 'done')),
          canWrite: false,
          canReadRequests: false,
          chain: ServiceChainService(),
          users: _FakeUsers(),
        ),
      );
      expect(find.text('İşlem tamamlandı'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('visit_create_follow_up')),
        findsNothing,
      );
      expect(requests, isEmpty);
    });

    testWidgets('takip talebi: neden tekrar gidiliyor ve önceki servis', (
      tester,
    ) async {
      _fakeApi({
        'GET /visits/3': (_) => _visitJson(
          3,
          result: 'parts_needed',
          notes: 'Adaptör ölçüldü, çıkış yok',
        ),
        'GET /users/technicians': (_) => [
          {'id': 8, 'full_name': 'Mehmet Usta'},
        ],
      });
      await pumpCard(
        tester,
        PreviousVisitCard(
          request: ServiceRequest.fromJson(
            _requestJson(
              9,
              followUpOf: 3,
              parts: '12V 2A adaptör',
              assignee: 8,
              reason: 'Adaptör yanmış',
            ),
          ),
          chain: ServiceChainService(),
          users: UserAdminService(),
        ),
      );
      expect(find.text('Adaptör yanmış'), findsOneWidget);
      expect(find.text('Gereken parça: 12V 2A adaptör'), findsOneWidget);
      expect(find.text('Atanan: Mehmet Usta'), findsOneWidget);
      expect(find.textContaining('SRV-3 ·'), findsOneWidget);
      expect(
        find.textContaining('Yapılan işlem: Adaptör ölçüldü, çıkış yok'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('previous_visit_row')));
      await tester.pumpAndSettle();
      expect(find.text('HEDEF /visits/3'), findsOneWidget);
    });

    testWidgets('müşteri kartı zinciri: servis → takip talebi → servis', (
      tester,
    ) async {
      _fakeApi({
        'GET /visits/': (_) => [
          _visitJson(3, result: 'parts_needed', date: '2026-10-01T10:00:00Z'),
          _visitJson(
            4,
            result: 'done',
            requestId: 9,
            date: '2026-10-04T10:00:00Z',
          ),
        ],
        'GET /service-requests/': (_) => [
          _requestJson(9, followUpOf: 3, status: 'completed', parts: 'Adaptör'),
          _requestJson(12, status: 'new'),
        ],
      });
      await pumpCard(
        tester,
        CustomerServiceChainCard(
          customerId: 1,
          canReadRequests: true,
          chain: ServiceChainService(),
        ),
      );
      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      // Yeni servis üstte; eski servisin altında ondan açılan talep.
      expect(
        top('customer_chain_visit_4'),
        lessThan(top('customer_chain_visit_3')),
      );
      expect(
        top('customer_chain_visit_3'),
        lessThan(top('customer_chain_request_9')),
      );
      expect(find.textContaining('SRV-3 takibi'), findsOneWidget);
      expect(find.text('Açık talep · Yeni'), findsOneWidget);
    });
  });

  test('buildServiceChain önceki servisi talep üzerinden bulur', () {
    final chain = buildServiceChain(
      [
        ServiceVisit.fromJson(_visitJson(3, result: 'revisit_needed')),
        ServiceVisit.fromJson(
          _visitJson(4, requestId: 9, date: '2026-10-06T10:00:00Z'),
        ),
      ],
      [ServiceRequest.fromJson(_requestJson(9, followUpOf: 3))],
    );
    expect([for (final e in chain) e.visit.id], [4, 3]);
    expect(chain.first.previous?.id, 3);
    expect(chain.last.followUps.single.id, 9);
    expect(chain.last.previous, isNull);
  });
}
