import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/local_product_image_store.dart';
import 'package:teklif_pro/core/selected_file.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/screens/products/product_form_screen.dart';
import 'package:teklif_pro/services/product_service.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

const _saveKey = Key('product-save-button');
const _pickKey = Key('product-image-pick');
const _removeKey = Key('product-image-remove');
const _previewKey = Key('product-image-preview');

Map<String, dynamic> _hikvision([Map<String, dynamic> extra = const {}]) => {
  'id': 5,
  'name': 'DS-2CD1023G2-LIUF',
  'model_code': 'DS-2CD1023G2-LIUF',
  'sku': 'v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8',
  'brand': 'Hikvision',
  'display_name': '2MP Fixed Bullet Network Kamera',
  'offer_description': 'Gece görüşlü kamera',
  'supplier': 'Güde',
  'category': 'Kamera ve Kayıt',
  'sub_category': 'IP',
  'device_type': 'Bullet',
  'unit': 'Adet',
  'price_currency': 'EUR',
  'list_price': 75.5,
  'service_price_usd': 55,
  'site_price_usd': 60,
  'vat_rate': 20,
  'track_inventory': true,
  'stock_quantity': 4,
  'reorder_level': 2,
  'source_image_path': 'assets/product_images_v075/x.png',
  'import_source': 'v075',
  'created_at': '2026-01-01T12:00:00Z',
  ...extra,
};

Map<String, dynamic> _cleanSku() => {
  'id': 6,
  'name': 'Kamera Montajı',
  'sku': 'CAM-01',
  'unit': 'Adet',
  'created_at': '2026-01-02T12:00:00Z',
};

class _FormService extends ProductService {
  final List<Map<String, dynamic>> raw;
  final created = <Map<String, dynamic>>[];
  final updated = <({int id, Map<String, dynamic> data})>[];

  _FormService(this.raw);

  @override
  Future<List<Product>> list({String? search}) async =>
      raw.map(Product.fromJson).toList();

  @override
  Future<Product> create(Map<String, dynamic> data) async {
    created.add(data);
    return Product.fromJson({
      'id': 99,
      'sku': 'PRD-AUTO0001',
      'created_at': '2026-01-05T12:00:00Z',
      ...data,
    });
  }

  @override
  Future<Product> update(int id, Map<String, dynamic> data) async {
    updated.add((id: id, data: data));
    final base = raw.firstWhere((item) => item['id'] == id);
    return Product.fromJson({...base, ...data});
  }
}

class _FakeStore extends ProductImageStore {
  final bool isSupported;
  final String? nextRef;
  final Object? error;
  final Set<String> known;

  _FakeStore({
    this.isSupported = true,
    this.nextRef,
    this.error,
    this.known = const {},
  });

  @override
  bool get supported => isSupported;

  @override
  Future<SelectedFile?> pickImage() async => null;

  @override
  Future<String> saveBytes(String originalName, Uint8List bytes) =>
      throw UnimplementedError();

  @override
  Future<String?> pickAndStore() async {
    if (error != null) throw error!;
    return nextRef;
  }

  @override
  ImageProvider? providerFor(String? ref) {
    if (ref == null) return null;
    return known.contains(ref) || ref == nextRef ? MemoryImage(_png) : null;
  }
}

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<_FormService> _pumpForm(
  WidgetTester tester, {
  required List<Map<String, dynamic>> catalog,
  String location = '/products/new',
  Size size = const Size(1400, 1000),
  ProductImageStore? store,
}) async {
  await _setSize(tester, size);
  final service = _FormService(catalog);
  final provider = ProductProvider(service: service);
  addTearDown(provider.dispose);
  final imageStore = store ?? _FakeStore();
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/products',
        builder: (_, _) => const Scaffold(body: Text('KATALOG-SAYFASI')),
      ),
      GoRoute(
        path: '/products/new',
        builder: (_, _) => ProductFormScreen(imageStore: imageStore),
      ),
      GoRoute(
        path: '/products/:id/edit',
        builder: (_, s) => ProductFormScreen(
          productId: int.parse(s.pathParameters['id']!),
          imageStore: imageStore,
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    ChangeNotifierProvider<ProductProvider>.value(
      value: provider,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

String _text(WidgetTester tester, String label) =>
    tester.widget<TextFormField>(_field(label)).controller!.text;

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(_saveKey));
  await tester.pumpAndSettle();
}

void main() {
  group('Yeni ürün formu', () {
    testWidgets('açılır; kimlik alanları ve görsel eylemi görünür, masaüstünde 2 kolon', (
      tester,
    ) async {
      await _pumpForm(tester, catalog: const []);

      for (final label in [
        'Marka',
        'Model Kodu',
        'Ürün Adı',
        'Kısa Ürün Adı',
        'Ana Kategori',
        'Alt Kategori',
        'Cihaz Tipi',
        'Teknoloji / Bağlantı',
        'Liste Fiyatı (USD)',
        'KDV Oranı (%)',
        'Servis Fiyatı (USD)',
        'Site Fiyatı (USD)',
        'Tedarikçi',
        'Kısa Teklif Açıklaması',
        'Teknik Açıklama',
      ]) {
        expect(_field(label), findsOneWidget, reason: label);
      }
      expect(find.text('Kimlik'), findsOneWidget);
      expect(find.text('Fiyat / Birim'), findsOneWidget);
      expect(find.byKey(_pickKey), findsOneWidget);
      expect(find.text('Görsel Ekle'), findsOneWidget);
      // Görsel yokken büyük "görsel bulunamadı" kutusu / ikonu yok.
      expect(find.byIcon(Icons.image_not_supported_outlined), findsNothing);
      expect(find.byKey(_previewKey), findsNothing);

      // Masaüstü: kimlik solda, fiyat sağ kolonda.
      final identity = tester.getTopLeft(find.text('Kimlik'));
      final pricing = tester.getTopLeft(find.text('Fiyat / Birim'));
      expect(pricing.dx, greaterThan(identity.dx + 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('dar pencerede tek kolona dikey kırılır', (tester) async {
      await _pumpForm(tester, catalog: const [], size: const Size(420, 900));
      final identity = tester.getTopLeft(find.text('Kimlik'));
      final pricing = tester.getTopLeft(find.text('Fiyat / Birim'));
      expect(pricing.dx, identity.dx);
      expect(pricing.dy, greaterThan(identity.dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('marka + model + ad + fiyat ile kaydeder; boş alanlar gönderilmez', (
      tester,
    ) async {
      final service = await _pumpForm(tester, catalog: const []);

      await tester.enterText(_field('Marka'), 'Hikvision');
      await tester.enterText(_field('Model Kodu'), 'DS-2CD1023G2-LIUF');
      await tester.enterText(_field('Ürün Adı'), 'Bullet Kamera');
      await tester.enterText(_field('Kısa Ürün Adı'), '2 MP Bullet IP Kamera');
      await tester.enterText(_field('Liste Fiyatı (USD)'), '75,5');
      await tester.enterText(_field('Servis Fiyatı (USD)'), '55');
      await tester.enterText(_field('Site Fiyatı (USD)'), '60');
      await _save(tester);

      expect(service.created, hasLength(1));
      final data = service.created.single;
      expect(data['brand'], 'Hikvision');
      expect(data['sku'], 'DS-2CD1023G2-LIUF');
      expect(data['name'], 'Bullet Kamera');
      expect(data['display_name'], '2 MP Bullet IP Kamera');
      expect(data['list_price'], 75.5);
      expect(data['service_price_usd'], 55.0);
      expect(data['site_price_usd'], 60.0);
      expect(data['price_currency'], 'USD');
      expect(data.containsKey('image_url'), isFalse);
      expect(data.values.where((v) => v == null), isEmpty);
      expect(find.text('KATALOG-SAYFASI'), findsOneWidget);
    });

    testWidgets('model boşsa sku gönderilmez (otomatik üretilir); ürün adı zorunlu', (
      tester,
    ) async {
      final service = await _pumpForm(tester, catalog: const []);

      await _save(tester);
      expect(find.text('Ürün adı zorunlu'), findsOneWidget);
      expect(service.created, isEmpty);

      await tester.enterText(_field('Ürün Adı'), 'Kablo Çekimi');
      await _save(tester);
      expect(service.created.single.containsKey('sku'), isFalse);
      expect(service.created.single['name'], 'Kablo Çekimi');
    });

    testWidgets('teklif açıklaması ürün adıyla aynıysa uyarır, engellemez', (
      tester,
    ) async {
      final service = await _pumpForm(tester, catalog: const []);

      await tester.enterText(_field('Ürün Adı'), 'Bullet Kamera');
      await tester.enterText(_field('Kısa Teklif Açıklaması'), '  bullet   KAMERA ');
      await tester.pump();
      expect(find.textContaining('Ürün adıyla aynı metin'), findsOneWidget);

      await tester.enterText(_field('Kısa Teklif Açıklaması'), 'Gece görüşlü, PoE');
      await tester.pump();
      expect(find.textContaining('Ürün adıyla aynı metin'), findsNothing);

      await _save(tester);
      expect(service.created.single['offer_description'], 'Gece görüşlü, PoE');
    });
  });

  group('Ürün düzenleme formu', () {
    testWidgets('mevcut değerleri yükler; dahili SKU görünmez ve model salt okunur', (
      tester,
    ) async {
      await _pumpForm(
        tester,
        catalog: [_hikvision()],
        location: '/products/5/edit',
      );

      expect(_text(tester, 'Marka'), 'Hikvision');
      expect(_text(tester, 'Ürün Adı'), 'DS-2CD1023G2-LIUF');
      expect(_text(tester, 'Model Kodu'), 'DS-2CD1023G2-LIUF');
      expect(_text(tester, 'Kısa Ürün Adı'), '2MP Fixed Bullet Network Kamera');
      expect(_text(tester, 'Kısa Teklif Açıklaması'), 'Gece görüşlü kamera');
      expect(_text(tester, 'Tedarikçi'), 'Güde');
      expect(_text(tester, 'Ana Kategori'), 'Kamera ve Kayıt');
      expect(_text(tester, 'Liste Fiyatı (EUR)'), '75.5');
      expect(_text(tester, 'Servis Fiyatı (EUR)'), '55');
      expect(find.byKey(const ValueKey('Para Birimi-EUR')), findsOneWidget);

      final model = tester.widget<TextFormField>(_field('Model Kodu'));
      expect(model.enabled, isNot(false));
      expect(
        tester.widget<TextField>(find.descendant(
          of: _field('Model Kodu'),
          matching: find.byType(TextField),
        )).readOnly,
        isTrue,
      );
      // Başlık Marka · Model · Kısa ad; dahili anahtar hiçbir yerde yok.
      expect(
        find.text('Hikvision · DS-2CD1023G2-LIUF · 2MP Fixed Bullet Network Kamera'),
        findsOneWidget,
      );
      expect(find.textContaining('v075'), findsNothing);
      expect(find.textContaining('cb26f66cbef8'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('marka/fiyat/kısa ad değişikliği kaydedilir; yalnız değişen alanlar, aynı ID', (
      tester,
    ) async {
      final service = await _pumpForm(
        tester,
        catalog: [_hikvision()],
        location: '/products/5/edit',
      );

      await tester.enterText(_field('Marka'), 'HIKVISION');
      await tester.enterText(_field('Liste Fiyatı (EUR)'), '80');
      await tester.enterText(_field('Kısa Ürün Adı'), '2 MP Bullet IP Kamera');
      await _save(tester);

      expect(service.updated, hasLength(1));
      expect(service.updated.single.id, 5);
      expect(service.updated.single.data, {
        'brand': 'HIKVISION',
        'list_price': 80.0,
        'display_name': '2 MP Bullet IP Kamera',
      });
      // Dahili SKU, para birimi, ad, katalog görseli hiç gönderilmedi.
      for (final untouched in [
        'sku',
        'name',
        'price_currency',
        'source_image_path',
        'image_url',
        'import_source',
      ]) {
        expect(
          service.updated.single.data.containsKey(untouched),
          isFalse,
          reason: untouched,
        );
      }
      expect(find.text('KATALOG-SAYFASI'), findsOneWidget);
    });

    testWidgets('değişiklik yoksa istek gönderilmez ve katalog sayfasına dönülür', (
      tester,
    ) async {
      final service = await _pumpForm(
        tester,
        catalog: [_hikvision()],
        location: '/products/5/edit',
      );

      await _save(tester);

      expect(service.updated, isEmpty);
      expect(service.created, isEmpty);
      expect(find.text('KATALOG-SAYFASI'), findsOneWidget);
    });

    testWidgets('boşaltılan isteğe bağlı alan açıkça null gönderilir', (tester) async {
      final service = await _pumpForm(
        tester,
        catalog: [_hikvision()],
        location: '/products/5/edit',
      );

      await tester.enterText(_field('Tedarikçi'), '   ');
      await _save(tester);

      expect(service.updated.single.data, {'supplier': null});
    });

    testWidgets('para birimi elle değişmedikçe korunur; değişirse gönderilir', (
      tester,
    ) async {
      final service = await _pumpForm(
        tester,
        catalog: [_hikvision()],
        location: '/products/5/edit',
      );

      await tester.tap(find.byKey(const ValueKey('Para Birimi-EUR')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TRY').last);
      await tester.pumpAndSettle();
      await _save(tester);

      expect(service.updated.single.data, {'price_currency': 'TRY'});
    });

    testWidgets('temiz SKU\'lu üründe model kodu SKU olarak düzenlenir', (tester) async {
      final service = await _pumpForm(
        tester,
        catalog: [_cleanSku()],
        location: '/products/6/edit',
      );

      expect(_text(tester, 'Model Kodu'), 'CAM-01');
      await tester.enterText(_field('Model Kodu'), 'CAM-02');
      await _save(tester);

      expect(service.updated.single.id, 6);
      expect(service.updated.single.data, {'sku': 'CAM-02'});
    });

    testWidgets('temiz SKU\'lu üründe model kodu boş bırakılamaz', (tester) async {
      final service = await _pumpForm(
        tester,
        catalog: [_cleanSku()],
        location: '/products/6/edit',
      );

      await tester.enterText(_field('Model Kodu'), '  ');
      await _save(tester);

      expect(find.text('Model kodu boş bırakılamaz'), findsOneWidget);
      expect(service.updated, isEmpty);
    });
  });

  group('Ürün görseli', () {
    testWidgets('katalog görseli varken önizleme; değiştirince yalnız image_url gönderilir', (
      tester,
    ) async {
      final service = await _pumpForm(
        tester,
        catalog: [_hikvision()],
        location: '/products/5/edit',
        store: _FakeStore(nextRef: 'local:u9.png'),
      );

      expect(find.byKey(_previewKey), findsOneWidget);
      expect(find.text('Görseli Değiştir'), findsOneWidget);
      expect(find.byKey(_removeKey), findsNothing);

      await tester.tap(find.byKey(_pickKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_removeKey), findsOneWidget);
      expect(find.byKey(_previewKey), findsOneWidget);

      await _save(tester);
      // Katalog orijinali (source_image_path) hiç gönderilmez / bozulmaz.
      expect(service.updated.single.data, {'image_url': 'local:u9.png'});
    });

    testWidgets('özel görsel kaldırılınca image_url null olur; katalog görseline dönülür', (
      tester,
    ) async {
      final service = await _pumpForm(
        tester,
        catalog: [_hikvision({'image_url': 'local:old.png'})],
        location: '/products/5/edit',
        store: _FakeStore(known: {'local:old.png'}),
      );

      expect(find.byKey(_removeKey), findsOneWidget);
      await tester.tap(find.byKey(_removeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_removeKey), findsNothing);
      // Katalog orijinali hâlâ önizlenir.
      expect(find.byKey(_previewKey), findsOneWidget);

      await _save(tester);
      expect(service.updated.single.data, {'image_url': null});
    });

    testWidgets('görseli olmayan üründe büyük yer tutucu yok; ekleyince önizleme çıkar', (
      tester,
    ) async {
      final service = await _pumpForm(
        tester,
        catalog: const [],
        store: _FakeStore(nextRef: 'local:u1.jpg'),
      );

      expect(find.text('Bu ürün için görsel eklenmedi.'), findsOneWidget);
      expect(find.byIcon(Icons.image_not_supported_outlined), findsNothing);
      expect(find.byKey(_previewKey), findsNothing);
      expect(find.byKey(_removeKey), findsNothing);

      await tester.tap(find.byKey(_pickKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_previewKey), findsOneWidget);
      expect(find.text('Görseli Değiştir'), findsOneWidget);

      await tester.enterText(_field('Ürün Adı'), 'Kablo');
      await _save(tester);
      expect(service.created.single['image_url'], 'local:u1.jpg');
    });

    testWidgets('görsel eklenemeyen platformda eylem gizlenir', (tester) async {
      await _pumpForm(
        tester,
        catalog: const [],
        store: _FakeStore(isSupported: false),
      );

      expect(find.byKey(_pickKey), findsNothing);
      expect(find.text('Bu platformda ürün görseli eklenemiyor.'), findsOneWidget);
    });

    testWidgets('geçersiz/büyük dosya hatası kullanıcıya gösterilir, form bozulmaz', (
      tester,
    ) async {
      final service = await _pumpForm(
        tester,
        catalog: [_hikvision()],
        location: '/products/5/edit',
        store: _FakeStore(
          error: const ProductImageException('Görsel en fazla 5 MB olabilir.'),
        ),
      );

      await tester.tap(find.byKey(_pickKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Görsel en fazla 5 MB olabilir.'), findsOneWidget);
      expect(find.byKey(_removeKey), findsNothing);

      await _save(tester);
      expect(service.updated, isEmpty);
    });
  });

  group('Yerleşim taşma kontrolü', () {
    for (final size in const [
      Size(360, 800),
      Size(600, 900),
      Size(900, 900),
      Size(1400, 1000),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()} yeni ve düzenleme formu taşmaz', (
        tester,
      ) async {
        await _pumpForm(
          tester,
          catalog: [
            _hikvision({
              'display_name': 'Çok uzun bir kısa ürün adı ' * 6,
              'offer_description': 'Uzun teklif açıklaması ' * 10,
            }),
          ],
          location: '/products/5/edit',
          size: size,
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final router = GoRouter.of(tester.element(find.byType(ProductFormScreen)));
        router.go('/products/new');
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
