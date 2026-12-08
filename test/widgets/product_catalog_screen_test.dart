import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/product_search.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/screens/products/products_screen.dart';
import 'package:teklif_pro/screens/products/widgets/product_catalog_row.dart';
import 'package:teklif_pro/services/product_service.dart';
import 'package:teklif_pro/widgets/products/product_image.dart';

Map<String, dynamic> rawProduct(int id, [Map<String, dynamic> fields = const {}]) => {
  'id': id,
  'name': 'Ürün $id',
  'sku': 'PRD-0000000$id',
  'service_price_usd': 55,
  'site_price_usd': 60,
  'created_at': '2026-01-0${id}T12:00:00Z',
  ...fields,
};

Product product(int id, [Map<String, dynamic> fields = const {}]) =>
    Product.fromJson(rawProduct(id, fields));

final hikvision = <String, dynamic>{
  'name': 'DS-2CD1023G2-LIUF',
  'model_code': 'DS-2CD1023G2-LIUF',
  'sku': 'v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8',
  'brand': 'Hikvision',
  'display_name': '2MP Fixed Bullet Network Kamera',
  'category': 'Kamera ve Kayıt',
  'sub_category': 'IP',
  'device_type': 'Bullet',
};

final seedItem = <String, dynamic>{
  'name': 'AE-DC2018-D1',
  'model_code': 'AE-DC2018-D1',
  'sku': 'seed|hikvision|ae-dc2018-d1|82bf921d2f7d',
  'brand': 'Hikvision',
  'category': 'Araç İçi Kamera',
};

class _CatalogService extends ProductService {
  final List<Map<String, dynamic>> raw;
  final deleted = <int>[];
  final updates = <({int id, Map<String, dynamic> data})>[];

  _CatalogService(this.raw);

  @override
  Future<List<Product>> list({String? search}) async => raw
      .map(Product.fromJson)
      .where((p) => matchesProductSearch(p, search ?? ''))
      .toList();

  @override
  Future<void> delete(int id) async => deleted.add(id);

  @override
  Future<Product> update(int id, Map<String, dynamic> data) async {
    updates.add((id: id, data: data));
    final base = raw.firstWhere((item) => item['id'] == id);
    return Product.fromJson({...base, ...data});
  }
}

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('ProductCatalogRow', () {
    Future<List<ProductRowAction>> pumpRow(
      WidgetTester tester,
      Product p, {
      double width = 1000,
    }) async {
      final actions = <ProductRowAction>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: ProductCatalogRow(product: p, onAction: actions.add),
              ),
            ),
          ),
        ),
      );
      return actions;
    }

    testWidgets('masaüstü: Marka · Model başlık, kısa ad, kategori, fiyat; sızıntı ve büyük placeholder yok', (
      tester,
    ) async {
      await pumpRow(tester, product(1, hikvision));

      expect(find.text('Hikvision · DS-2CD1023G2-LIUF'), findsOneWidget);
      expect(find.text('2MP Fixed Bullet Network Kamera'), findsOneWidget);
      expect(find.text('Kamera ve Kayıt / IP / Bullet'), findsOneWidget);
      expect(find.text('Servis: 55,00 USD'), findsOneWidget);
      expect(find.text('Site: 60,00 USD'), findsOneWidget);
      expect(find.text('Aktif'), findsOneWidget);
      expect(find.textContaining('v075'), findsNothing);
      expect(find.textContaining('|'), findsNothing);
      expect(find.textContaining('cb26f66cbef8'), findsNothing);
      // Görsel yoksa yer tutucu kutu / ikon üretilmez.
      expect(find.byType(ProductImage), findsNothing);
      expect(find.byIcon(Icons.image_not_supported_outlined), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('görsel varsa küçük görsel gösterilir', (tester) async {
      await pumpRow(
        tester,
        product(1, {
          ...hikvision,
          'source_image_path': 'assets/product_images/camera.png',
        }),
      );
      expect(find.byType(ProductImage), findsOneWidget);
      expect(tester.getSize(find.byType(ProductImage)).width, 44);
    });

    testWidgets('tek tık detay, çift tık düzenle açar', (tester) async {
      final actions = await pumpRow(tester, product(1, hikvision));

      await tester.tap(find.text('Hikvision · DS-2CD1023G2-LIUF'));
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(actions, [ProductRowAction.open]);

      actions.clear();
      final target = find.text('Hikvision · DS-2CD1023G2-LIUF');
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(target);
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(actions, [ProductRowAction.edit]);
    });

    testWidgets('sağ tık menüsü: düzenle / pasife al; menü açmak tek başına işlem yapmaz', (
      tester,
    ) async {
      final actions = await pumpRow(tester, product(1, hikvision));

      await tester.tap(
        find.text('2MP Fixed Bullet Network Kamera'),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(find.text('Ürünü Göster'), findsOneWidget);
      expect(find.text('Düzenle'), findsOneWidget);
      expect(find.text('Pasife Al'), findsOneWidget);
      expect(find.text('Aktif Yap'), findsNothing);
      expect(actions, isEmpty);

      await tester.tap(find.text('Pasife Al'));
      await tester.pumpAndSettle();
      expect(actions, [ProductRowAction.deactivate]);
    });

    testWidgets('pasif üründe "Aktif Yap" sunulur', (tester) async {
      final actions = await pumpRow(
        tester,
        product(1, {...hikvision, 'is_active': false}),
      );
      expect(find.text('Pasif'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Pasife Al'), findsNothing);
      await tester.tap(find.text('Aktif Yap'));
      await tester.pumpAndSettle();
      expect(actions, [ProductRowAction.activate]);
    });

    for (final width in [360.0, 480.0, 760.0, 1400.0]) {
      testWidgets('genişlik $width: taşma yok', (tester) async {
        await _setSize(tester, Size(width, 900));
        await pumpRow(
          tester,
          product(1, {
            ...hikvision,
            'display_name':
                'Çok uzun bir kısa ürün adı '
                've dış ortam gece görüşlü kamera açıklaması ' * 3,
            'offer_description': 'Uzun teklif açıklaması ' * 12,
            'supplier': 'Güde Teknoloji Güvenlik Sistemleri Tedarikçisi',
            'list_price': 120,
            'track_inventory': true,
            'stock_quantity': 1,
            'reorder_level': 5,
          }),
          width: width,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('ProductsScreen katalog', () {
    Future<_CatalogService> pumpScreen(
      WidgetTester tester,
      List<Map<String, dynamic>> raw,
      Size size,
    ) async {
      await _setSize(tester, size);
      final service = _CatalogService(raw);
      final provider = ProductProvider(service: service);
      final auth = AuthProvider();
      addTearDown(provider.dispose);
      addTearDown(auth.dispose);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const ProductsScreen()),
          GoRoute(path: '/products', builder: (_, _) => const ProductsScreen()),
          GoRoute(
            path: '/products/new',
            builder: (_, _) => const Scaffold(body: Text('yeni-form')),
          ),
          GoRoute(
            path: '/products/:id/edit',
            builder: (_, s) =>
                Scaffold(body: Text('edit-${s.pathParameters['id']}')),
          ),
          GoRoute(
            path: '/products/:id',
            builder: (_, s) =>
                Scaffold(body: Text('detail-${s.pathParameters['id']}')),
          ),
        ],
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ProductProvider>.value(value: provider),
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      return service;
    }

    testWidgets('gerçek katalog biçimi: hiçbir satırda dahili SKU/hash görünmez', (
      tester,
    ) async {
      await pumpScreen(tester, [
        rawProduct(1, hikvision),
        rawProduct(2, seedItem),
        rawProduct(3, {'name': 'Kablo Çekimi', 'sku': 'SRV-01'}),
      ], const Size(1400, 1000));

      expect(find.text('Hikvision · DS-2CD1023G2-LIUF'), findsOneWidget);
      expect(find.text('Hikvision · AE-DC2018-D1'), findsOneWidget);
      expect(find.text('SRV-01'), findsOneWidget);
      expect(find.textContaining('v075'), findsNothing);
      expect(find.textContaining('seed'), findsNothing);
      expect(find.textContaining('|'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('filtre paneli kapalı başlar; arama ve kategori ayrı ayrı temizlenir', (tester) async {
      await pumpScreen(tester, [
        rawProduct(1, hikvision),
        rawProduct(2, seedItem),
      ], const Size(390, 900));
      final toggle = find.text('Filtreler');
      final search = find.byType(TextField);
      expect(toggle, findsOneWidget);
      expect(find.text('Kategori'), findsNothing);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final category = find.byWidgetPredicate((w) =>
          w is DropdownButtonFormField<String> && w.decoration.labelText == 'Kategori');
      await tester.ensureVisible(category);
      await tester.tap(category);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamera ve Kayıt').last);
      await tester.pumpAndSettle();
      final counted = find.text('Filtreler (1)');
      await tester.ensureVisible(counted);
      await tester.tap(counted);
      await tester.pumpAndSettle();
      final categoryChip = find.text('Kategori: Kamera ve Kayıt');
      expect(categoryChip, findsOneWidget);
      await tester.enterText(search, 'hikvision');
      await tester.pump(const Duration(milliseconds: 301));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Aramayı temizle'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(categoryChip, findsOneWidget);
      await tester.enterText(search, 'hikvision');
      await tester.pump(const Duration(milliseconds: 301));
      await tester.pumpAndSettle();
      await tester.tap(categoryChip);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, 'hikvision');
      expect(toggle, findsOneWidget);
      expect(find.text('Hikvision · AE-DC2018-D1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('pasif yönetim seçimi aktif teklif ürünlerini değiştirmez', () async {
      final provider = ProductProvider(service: _CatalogService([rawProduct(1, hikvision)]));
      addTearDown(provider.dispose);
      await provider.load();
      final inactive = product(2, {...seedItem, 'is_active': false});
      provider.selectInactiveProduct(inactive);
      expect(provider.managedProduct(2), same(inactive));
      expect(provider.items.map((p) => p.id), [1]);
      expect(provider.managedProduct(3), isNull);
    });

    testWidgets('sunucu araması model koduyla ürünü bulur', (tester) async {
      await pumpScreen(tester, [
        rawProduct(1, hikvision),
        rawProduct(2, seedItem),
      ], const Size(1400, 1000));

      await tester.enterText(find.byType(TextField), '1023');
      await tester.pump(const Duration(milliseconds: 301));
      await tester.pumpAndSettle();

      expect(find.text('Hikvision · DS-2CD1023G2-LIUF'), findsOneWidget);
      expect(find.text('Hikvision · AE-DC2018-D1'), findsNothing);
    });

    testWidgets('çift tık düzenlemeye, tek tık detaya gider', (tester) async {
      await pumpScreen(tester, [rawProduct(1, hikvision)], const Size(1400, 1000));

      final target = find.text('Hikvision · DS-2CD1023G2-LIUF');
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.text('edit-1'), findsOneWidget);
    });

    testWidgets('pasife alma onay ister; iptalde hiçbir şey yapılmaz, onayda yalnız pasife alınır', (
      tester,
    ) async {
      final service = await pumpScreen(tester, [
        rawProduct(1, hikvision),
      ], const Size(1400, 1000));

      Future<void> openDeactivateDialog() async {
        await tester.tap(
          find.text('Hikvision · DS-2CD1023G2-LIUF'),
          buttons: kSecondaryMouseButton,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pasife Al'));
        await tester.pumpAndSettle();
      }

      await openDeactivateDialog();
      expect(find.text('Ürünü Pasife Al'), findsOneWidget);
      // Onay metni sunum etiketini kullanır, dahili anahtarı değil.
      expect(
        find.textContaining('Hikvision · DS-2CD1023G2-LIUF · 2MP Fixed Bullet'),
        findsOneWidget,
      );
      expect(find.textContaining('v075'), findsNothing);
      await tester.tap(find.text('İptal'));
      await tester.pumpAndSettle();
      expect(service.deleted, isEmpty);
      expect(find.text('Hikvision · DS-2CD1023G2-LIUF'), findsOneWidget);

      await openDeactivateDialog();
      await tester.tap(find.widgetWithText(FilledButton, 'Pasife Al'));
      await tester.pumpAndSettle();
      expect(service.deleted, [1]);
    });

    testWidgets('pasif ürün "Aktif Yap" ile yeniden etkinleşir (yalnız is_active gönderilir)', (
      tester,
    ) async {
      final service = await pumpScreen(tester, [
        rawProduct(1, {...hikvision, 'is_active': false}),
      ], const Size(1400, 1000));

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aktif Yap'));
      await tester.pumpAndSettle();

      expect(service.updates, hasLength(1));
      expect(service.updates.single.id, 1);
      expect(service.updates.single.data, {'is_active': true});
      expect(service.deleted, isEmpty);
    });

    testWidgets('mobil genişlikte taşma olmadan listelenir', (tester) async {
      await pumpScreen(tester, [
        rawProduct(1, hikvision),
        rawProduct(2, seedItem),
      ], const Size(360, 900));

      // Tembel listedeki ikinci ürünü görünür alana getir.
      await tester.scrollUntilVisible(
        find.text('Hikvision · DS-2CD1023G2-LIUF'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Hikvision · DS-2CD1023G2-LIUF'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
