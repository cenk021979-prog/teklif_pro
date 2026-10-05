import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/api_client.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/providers/customer_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/visit_provider.dart';
import 'package:teklif_pro/screens/visits/service_form_screen.dart';
import 'package:teklif_pro/screens/visits/widgets/service_photo_picker.dart';
import 'package:teklif_pro/services/service_photo_service.dart';

/// TP-021 sade mobil servis formu: alan sırası, ayardan gelen standart bedel,
/// kayıtlı satış fiyatı, ücretsiz serviste işçilik, v2 kayıt gövdesi.
void main() {
  late Map<String, dynamic>? posted;
  late List<String> visitCalls;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
  });

  Map<String, dynamic> product(
    int id,
    String name,
    double price,
    bool service,
  ) => {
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
    'track_inventory': true,
    'stock_quantity': 0,
    'reorder_level': 0,
    'is_service_material': service,
    'is_active': true,
    'created_at': '2026-10-01T00:00:00Z',
    'updated_at': '2026-10-01T00:00:00Z',
  };

  Map<String, dynamic> savedVisit() => {
    'id': 77,
    'customer_id': 1,
    'service_code': 'SRV261005-000077',
    'scheduled_date': '2026-10-05T10:00:00Z',
    'status': 'completed',
    'labor_amount_usd': 0,
    'labor_amount': 2500,
    'vat_rate': 20,
    'material_total_usd': 0,
    'material_total': 250,
    'vat_total_usd': 0,
    'vat_total': 550,
    'grand_total_usd': 0,
    'grand_total': 3300,
    'created_at': '2026-10-05T10:00:00Z',
    'pricing_version': 2,
    'items': [],
  };

  Future<void> pumpForm(
    WidgetTester tester, {
    ServicePhotoPicker? picker,
    ServicePhotoService? photos,
  }) async {
    tester.view.physicalSize = const Size(420, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    posted = null;
    visitCalls = [];
    final interceptor = InterceptorsWrapper(
      onRequest: (options, handler) {
        Object data = [];
        if (options.path == '/customers/') {
          data = [
            {'id': 1, 'company_name': 'Test Firma', 'is_active': true},
          ];
        } else if (options.path == '/products/') {
          data = [
            product(10, '12V adaptör', 250, true),
            product(11, 'NVR 16 kanal', 9000, false),
          ];
        } else if (options.path == '/settings/service') {
          data = {'standard_fee_try': 2500};
        } else if (options.path == '/visits/' && options.method == 'POST') {
          posted = Map<String, dynamic>.from(options.data as Map);
          visitCalls.add('POST');
          data = savedVisit();
        } else if (options.path == '/visits/77' && options.method == 'PUT') {
          final body = options.data as Map;
          visitCalls.add('PUT ${body.containsKey('pricing_version')}');
          data = savedVisit();
        } else if (options.path == '/visits/') {
          data = [];
        }
        handler.resolve(
          Response(requestOptions: options, statusCode: 200, data: data),
        );
      },
    );
    ApiClient.instance.interceptors.add(interceptor);
    addTearDown(() => ApiClient.instance.interceptors.remove(interceptor));

    final router = GoRouter(
      initialLocation: '/visits/new',
      routes: [
        GoRoute(
          path: '/visits/new',
          builder: (_, _) => ServiceFormScreen(
            photoPicker: picker ?? _FakePicker(camera: false),
            photoService: photos ?? _FakePhotoService(),
          ),
        ),
        GoRoute(
          path: '/visits/:id',
          builder: (_, s) => Text('DETAY ${s.pathParameters['id']}'),
        ),
        GoRoute(path: '/visits', builder: (_, _) => const Text('LİSTE')),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => CustomerProvider()),
          ChangeNotifierProvider(create: (_) => ProductProvider()),
          ChangeNotifierProvider(create: (_) => VisitProvider()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('bölüm sırası ve kaldırılan alanlar', (tester) async {
    await pumpForm(tester);
    final titles = [
      'Firma',
      'Kullanılan Servis Malzemeleri',
      'Yapılan İşlem / Teknisyen Notu',
      'Müşteri Notu',
      'Servis Fotoğrafları',
      'Servis Ücreti',
      'Servis İndirimi ve Malzeme İndirimi',
      'Ödenecek Toplam',
    ];
    final dy = [
      for (final t in titles) tester.getTopLeft(find.text(t).first).dy,
    ];
    expect(dy, [...dy]..sort());
    expect(find.text('Servis Formunu Kaydet'), findsOneWidget);
    for (final removed in [
      'Planlanan Tarih',
      'Durum',
      'Teknik Personel',
      'Şikayet / Talep',
      'Ücret durumu',
      'KDV',
    ]) {
      expect(find.text(removed), findsNothing, reason: removed);
    }
  });

  testWidgets('standart bedel ayardan gelir; malzeme fiyatı katalogdan; '
      'ücretsizde işçilik düşer; kayıt v2 gövdesidir', (tester) async {
    await pumpForm(tester);
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('service_form_labor')),
          )
          .controller!
          .text,
      '2500',
    );
    // 2500 + KDV 500 = 3000
    expect(find.text('3.000 TL'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('quote_customer_field')),
      'Test',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Firma').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('service_form_add_material')));
    await tester.pumpAndSettle();
    // Varsayılan sekme servis malzemeleri: NVR (servis malzemesi değil) görünmez.
    expect(find.text('NVR 16 kanal'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('service_material_10')));
    await tester.pumpAndSettle();
    expect(find.text('12V adaptör'), findsOneWidget);
    // 250 + 2500 = 2750; KDV 550 → 3300
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('service_form_grand_total')))
          .data,
      '3.300 TL',
    );

    await tester.tap(find.text('Ücretsiz'));
    await tester.pumpAndSettle();
    // İşçilik 0, malzeme ücretli: 250 + 50 = 300
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('service_form_grand_total')))
          .data,
      '300 TL',
    );
    await tester.tap(find.text('Ücretli'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('service_form_save')));
    await tester.pumpAndSettle();
    expect(posted, isNotNull);
    expect(posted!['pricing_version'], 2);
    expect(posted!['customer_id'], 1);
    expect(posted!['charge_type'], 'paid');
    expect(posted!['labor_amount_try'], 2500);
    expect(
      posted!.keys,
      isNot(anyOf(contains('status'), contains('technician_name'))),
    );
    expect(posted!.containsKey('scheduled_date'), isFalse);
    final item = (posted!['items'] as List).single as Map;
    expect(item['product_id'], 10);
    expect(item['price_currency'], 'TRY');
    expect(item['unit_list_price'], 250);
    expect(find.text('DETAY 77'), findsOneWidget);
  });

  testWidgets('kamera desteklenmiyorsa yalnız galeri düğmesi görünür', (
    tester,
  ) async {
    await pumpForm(tester, picker: _FakePicker(camera: false));
    expect(
      find.byKey(const ValueKey('service_form_photo_camera')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('service_form_photo_gallery')),
      findsOneWidget,
    );
  });

  testWidgets('fotoğraf yüklemesi yarım kalırsa form açık kalır; tekrar '
      'kayıt güncellemedir ve yalnız eksik fotoğraf aynı kimlikle gider', (
    tester,
  ) async {
    final photos = _FakePhotoService()..failNames.add('b.jpg');
    await pumpForm(tester, picker: _FakePicker(camera: true), photos: photos);
    expect(
      find.byKey(const ValueKey('service_form_photo_camera')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('quote_customer_field')),
      'Test',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Firma').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('service_form_photo_gallery')));
    await tester.pumpAndSettle();
    expect(find.text('Kaydedilmedi'), findsNWidgets(2));
    await tester.enterText(
      find.widgetWithText(TextField, 'Açıklama (isteğe bağlı)').first,
      'Pano önce',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('service_form_save')));
    await tester.pumpAndSettle();
    expect(visitCalls, ['POST']);
    expect(find.text('Yüklendi'), findsOneWidget);
    expect(find.textContaining('Yüklenemedi'), findsOneWidget);
    expect(find.textContaining('1 fotoğraf yüklenemedi'), findsOneWidget);
    expect(find.text('DETAY 77'), findsNothing);
    expect(photos.uploads.first.$2, 'Pano önce');
    final failedUid = photos.uploads.last.$1;

    photos.failNames.clear();
    await tester.tap(find.byKey(const ValueKey('service_form_save')));
    await tester.pumpAndSettle();
    expect(visitCalls, ['POST', 'PUT false']);
    expect(photos.uploads, hasLength(3));
    expect(photos.uploads.last.$1, failedUid);
    expect(find.text('DETAY 77'), findsOneWidget);
  });
}

class _FakePicker implements ServicePhotoPicker {
  final bool camera;

  _FakePicker({required this.camera});

  @override
  bool get supportsCamera => camera;

  @override
  Future<List<PickedPhoto>> pick({required bool camera}) async => [
    PickedPhoto(
      bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 1]),
      name: 'a.jpg',
    ),
    PickedPhoto(
      bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 2]),
      name: 'b.jpg',
    ),
  ];
}

class _FakePhotoService extends ServicePhotoService {
  final failNames = <String>{};

  /// (client_uid, açıklama) — her yükleme denemesi.
  final uploads = <(String, String?)>[];
  var _nextId = 1;

  @override
  Future<List<ServicePhoto>> list(int visitId) async => [];

  @override
  Future<ServicePhoto> upload(
    int visitId, {
    required String clientUid,
    required Uint8List bytes,
    String? fileName,
    String? caption,
  }) async {
    uploads.add((clientUid, caption));
    if (failNames.contains(fileName)) {
      throw DioException(
        requestOptions: RequestOptions(path: '/visits/$visitId/photos'),
        type: DioExceptionType.connectionError,
      );
    }
    final id = _nextId++;
    return ServicePhoto(
      id: id,
      visitId: visitId,
      clientUid: clientUid,
      storedPath: '2026-10/SRV_0$id.jpg',
      contentType: 'image/jpeg',
      sizeBytes: bytes.length,
      caption: caption,
    );
  }
}
