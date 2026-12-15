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
import 'package:teklif_pro/screens/visits/visit_form_screen.dart';
import 'package:teklif_pro/screens/visits/widgets/service_photo_picker.dart';
import 'package:teklif_pro/services/service_photo_service.dart';
import 'package:teklif_pro/services/service_settings_service.dart';

/// TP-021 sade mobil servis formu: alan sırası, ayardan gelen standart bedel,
/// kayıtlı satış fiyatı, ücretsiz serviste işçilik, v2 kayıt gövdesi.
/// Karar kaydı 2026-10-06: servis sonucu zorunlu, SERVİSİ KAPAT.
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

  Future<void> selectResult(WidgetTester tester, String key) async {
    final chip = find.byKey(ValueKey('service_form_result_$key'));
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }

  Future<void> pumpForm(
    WidgetTester tester, {
    int? editVersion,
    ServicePhotoPicker? picker,
    ServicePhotoService? photos,
    ServiceSettingsService? settings,
  }) async {
    tester.view.physicalSize = const Size(420, 3400);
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
        } else if (options.path == '/visits/42' && options.method == 'PUT') {
          visitCalls.add('PUT 42');
          data = {...savedVisit(), 'id': 42};
        } else if (options.path == '/visits/' && editVersion != null) {
          data = [
            {
              ...savedVisit(),
              'id': 42,
              'service_code': 'SRV-42',
              'service_request_id': 16,
              'pricing_version': editVersion,
              'technician_notes': 'Önceki işlem',
              'service_result': 'done',
              'actual_date': '2026-10-05T10:00:00Z',
              'exchange_rate': 45,
              'labor_amount_try': 200,
              'items': [
                {
                  'id': 18,
                  'material_name': 'Adaptör',
                  'price_currency': 'TRY',
                  'unit_list_price': 250,
                  'unit_price_usd': 5,
                  'quantity': 2,
                },
              ],
            },
          ];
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
          builder: (_, _) => editVersion == 1
              ? const VisitFormScreen(visitId: 42)
              : ServiceFormScreen(
                  visitId: editVersion == null ? null : 42,
                  photoPicker: picker ?? _FakePicker(camera: false),
                  photoService: photos ?? _FakePhotoService(),
                  settingsService: settings,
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

  for (final version in [1, 2]) {
    testWidgets('v$version Farklı Kaydet bağımsız servis oluşturur', (
      tester,
    ) async {
      final photos = _FakePhotoService();
      await pumpForm(tester, editVersion: version, photos: photos);
      final notes = find.widgetWithText(TextFormField, 'Önceki işlem');
      await tester.enterText(notes, 'Yeni işlem');
      await tester.pumpAndSettle();
      final copy = find.text('Farklı Kaydet');
      await tester.ensureVisible(copy);
      await tester.pumpAndSettle();
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(visitCalls, ['POST']);
      expect(posted!['customer_id'], 1);
      expect(posted!['technician_notes'], 'Yeni işlem');
      expect(posted!['items'].single['quantity'], 2);
      expect(posted!['items'].single.containsKey('id'), isFalse);
      for (final key in [
        'id',
        'service_code',
        'service_request_id',
        'actual_date',
        'invoice_id',
        'photos',
        'signature',
        'follow_up',
      ]) {
        expect(posted!.containsKey(key), isFalse, reason: key);
      }
      if (version == 1) {
        expect(posted!['status'], 'scheduled');
      } else {
        expect(posted!['pricing_version'], 2);
        expect(posted!.containsKey('status'), isFalse);
        expect(posted!.containsKey('exchange_rate'), isFalse);
      }
      expect(photos.uploads, isEmpty);
      expect(find.text('DETAY 77'), findsOneWidget);
    });
    testWidgets('v$version normal kaydet kaynak servisi günceller', (
      tester,
    ) async {
      await pumpForm(tester, editVersion: version);
      final save = find.byKey(
        ValueKey(version == 1 ? 'visit_submit_button' : 'service_form_save'),
      );
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(visitCalls, ['PUT 42']);
      expect(find.text('DETAY 42'), findsOneWidget);
    });
  }

  testWidgets('bölüm sırası ve kaldırılan alanlar', (tester) async {
    await pumpForm(tester);
    final titles = [
      'Firma',
      'Kullanılan Servis Malzemeleri',
      'Yapılan İşlem / Teknisyen Notu',
      'Müşteri Notu',
      'Servis Fotoğrafları',
      'Servis Sonucu',
      'Servis Ücreti',
      'Servis İndirimi ve Malzeme İndirimi',
      'Ödenecek Toplam',
    ];
    final dy = [
      for (final t in titles) tester.getTopLeft(find.text(t).first).dy,
    ];
    expect(dy, [...dy]..sort());
    expect(find.text('SERVİSİ KAPAT'), findsOneWidget);
    expect(find.text('Farklı Kaydet'), findsNothing);
    // Takip talebi bölümü yalnız parça/tekrar ziyaret sonucunda görünür.
    expect(
      find.byKey(const ValueKey('service_form_follow_up_section')),
      findsNothing,
    );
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

    // Sonuç seçilmeden servis kapanmaz.
    await tester.tap(find.byKey(const ValueKey('service_form_save')));
    await tester.pumpAndSettle();
    expect(posted, isNull);
    expect(find.text('Servis sonucunu seçin'), findsOneWidget);
    await selectResult(tester, 'done');

    await tester.tap(find.byKey(const ValueKey('service_form_save')));
    await tester.pumpAndSettle();
    expect(posted, isNotNull);
    expect(posted!['service_result'], 'done');
    expect(posted!.containsKey('follow_up'), isFalse);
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

  /// [target]'ın merkezinden her yöne ~24dp uzaktaki noktalara gerçek hit-test
  /// atar: nokta hedefin render ağacına düşmüyorsa dokunma alanı 48dp'den küçüktür.
  void expectHitbox48(WidgetTester tester, Finder target, String reason) {
    expect(target, findsWidgets, reason: reason);
    final root = tester.renderObject(target.first);
    final center = tester.getCenter(target.first);
    for (final delta in const [
      Offset(23.5, 0),
      Offset(-23.5, 0),
      Offset(0, 23.5),
      Offset(0, -23.5),
    ]) {
      var hit = false;
      for (final entry in tester.hitTestOnBinding(center + delta).path) {
        RenderObject? node = entry.target is RenderObject
            ? entry.target as RenderObject
            : null;
        while (node != null && !hit) {
          hit = identical(node, root);
          node = node.parent;
        }
        if (hit) break;
      }
      expect(hit, isTrue, reason: '$reason: merkezden $delta noktası dışarıda');
    }
  }

  Future<void> addCustomerAndMaterial(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const ValueKey('quote_customer_field')),
      'Test',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Firma').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('service_form_add_material')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('service_material_10')));
    await tester.pumpAndSettle();
  }

  testWidgets('ana eylemlerin gerçek dokunma alanı en az 48dp '
      '(kamera destekli)', (tester) async {
    await pumpForm(tester, picker: _FakePicker(camera: true));
    await addCustomerAndMaterial(tester);
    await tester.tap(find.byKey(const ValueKey('service_form_photo_gallery')));
    await tester.pumpAndSettle();

    final targets = <String, Finder>{
      'malzeme ekle': find.byKey(const ValueKey('service_form_add_material')),
      'miktar azalt': find.byTooltip('Azalt'),
      'miktar alanı': find.widgetWithText(TextField, '1'),
      'miktar artır': find.byTooltip('Artır'),
      'malzeme kaldır': find.byTooltip('Kaldır'),
      'fotoğraf çek': find.byKey(const ValueKey('service_form_photo_camera')),
      'galeriden seç': find.byKey(const ValueKey('service_form_photo_gallery')),
      'fotoğraf kaldır': find.byTooltip('Fotoğrafı kaldır'),
      'servis sonucu': find.byKey(const ValueKey('service_form_result_done')),
      'kaydet': find.byKey(const ValueKey('service_form_save')),
    };
    for (final MapEntry(:key, :value) in targets.entries) {
      await tester.ensureVisible(value.first);
      await tester.pumpAndSettle();
      if (key == 'miktar azalt') continue; // 1 adette devre dışı; aşağıda.
      expectHitbox48(tester, value, key);
    }
  });

  testWidgets('ücret seçimi segmentleri 48dp dışından da seçilir', (
    tester,
  ) async {
    await pumpForm(tester);
    SegmentedButton<String> segmented() =>
        tester.widget(find.byKey(const ValueKey('service_form_charge_type')));
    expect(segmented().selected, {'paid'});
    final free = tester.getCenter(find.text('Ücretsiz'));
    final paid = tester.getCenter(find.text('Ücretli'));
    final height = tester
        .getSize(find.byKey(const ValueKey('service_form_charge_type')))
        .height;
    expect(height, greaterThanOrEqualTo(48));
    // Segment metninin 23dp üstü ve altı hâlâ aynı segmenti seçer.
    await tester.tapAt(free + const Offset(0, -23));
    await tester.pumpAndSettle();
    expect(segmented().selected, {'free'});
    await tester.tapAt(paid + const Offset(0, 23));
    await tester.pumpAndSettle();
    expect(segmented().selected, {'paid'});
    await tester.tapAt(free + const Offset(0, 23));
    await tester.pumpAndSettle();
    expect(segmented().selected, {'free'});
  });

  testWidgets('miktar azaltma düğmesi 48dp ve 2 adette etkin', (tester) async {
    await pumpForm(tester);
    await addCustomerAndMaterial(tester);
    await tester.tap(find.byTooltip('Artır'));
    await tester.pumpAndSettle();
    expectHitbox48(tester, find.byTooltip('Azalt'), 'miktar azalt');
    await tester.tap(find.byTooltip('Azalt'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '1'), findsOneWidget);
  });

  testWidgets('kamera desteklenmiyorsa kalan fotoğraf eylemi 48dp kalır', (
    tester,
  ) async {
    await pumpForm(tester, picker: _FakePicker(camera: false));
    expect(
      find.byKey(const ValueKey('service_form_photo_camera')),
      findsNothing,
    );
    expectHitbox48(
      tester,
      find.byKey(const ValueKey('service_form_photo_gallery')),
      'galeriden seç',
    );
    expectHitbox48(
      tester,
      find.byKey(const ValueKey('service_form_save')),
      'kaydet',
    );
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
    expect(find.text('Kaydedilmedi · Galeriden eklendi'), findsNWidgets(2));
    await tester.enterText(
      find.widgetWithText(TextField, 'Açıklama (isteğe bağlı)').first,
      'Pano önce',
    );
    await tester.pumpAndSettle();
    await selectResult(tester, 'done');

    await tester.tap(find.byKey(const ValueKey('service_form_save')));
    await tester.pumpAndSettle();
    expect(visitCalls, ['POST']);
    expect(find.text('Yüklendi · Galeriden eklendi'), findsOneWidget);
    expect(photos.sources, ['gallery', 'gallery']);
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

  testWidgets('loaded standard fee keeps an untouched form pristine', (
    tester,
  ) async {
    await pumpForm(tester);
    final fee = find.byKey(const ValueKey('service_form_labor'));
    expect(tester.widget<TextFormField>(fee).controller!.text, '2500');

    await tester.tap(find.byTooltip('Geri (Servisler)'));
    await tester.pumpAndSettle();

    expect(
      find.text(String.fromCharCodes([76, 304, 83, 84, 69])),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('service_form_leave_stay')), findsNothing);
  });

  testWidgets(
    'ayar hatası açıkça gösterilir ve yeniden deneme manuel bedeli korur',
    (tester) async {
      final settings = _RetrySettingsService();
      await pumpForm(tester, settings: settings);
      final fee = find.byKey(const ValueKey('service_form_labor'));
      expect(tester.widget<TextFormField>(fee).controller!.text, isEmpty);
      expect(
        find.text(
          'Standart bedel ayarlardan yüklenemedi. Elle girebilir veya yeniden deneyebilirsiniz.',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('service_form_fee_retry')),
        findsOneWidget,
      );
      expect(settings.calls, 1);

      await tester.enterText(fee, '1234');
      await tester.tap(find.byKey(const ValueKey('service_form_fee_retry')));
      await tester.pumpAndSettle();

      expect(settings.calls, 2);
      expect(tester.widget<TextFormField>(fee).controller!.text, '1234');
      expect(
        find.byKey(const ValueKey('service_form_fee_retry')),
        findsNothing,
      );
      expect(find.text('Girdiğiniz servis bedeli korunuyor.'), findsOneWidget);
      expect(find.text('1.500 TL'), findsWidgets);
    },
  );
}

class _RetrySettingsService extends ServiceSettingsService {
  var calls = 0;

  @override
  Future<double> getStandardFeeTry() async {
    calls++;
    if (calls == 1) throw StateError('synthetic settings failure');
    return 4100;
  }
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
  final sources = <String?>[];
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
    String? source,
  }) async {
    uploads.add((clientUid, caption));
    sources.add(source);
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
      source: source,
    );
  }
}
