import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/product_image_path.dart';
import 'package:teklif_pro/core/product_search.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/screens/products/products_screen.dart';
import 'package:teklif_pro/services/product_service.dart';
import 'package:teklif_pro/widgets/products/product_image.dart';

Product product({int id = 1, Map<String, dynamic> fields = const {}}) =>
    Product.fromJson({
      'id': id,
      'name': 'DS-2CD Kamera',
      'sku': 'CAM-01',
      'created_at': '2026-01-01T12:00:00Z',
      ...fields,
    });

class _PendingService extends ProductService {
  final requests = <({String? search, Completer<List<Product>> result})>[];

  @override
  Future<List<Product>> list({String? search}) {
    final result = Completer<List<Product>>();
    requests.add((search: search, result: result));
    return result.future;
  }
}

class _CatalogService extends ProductService {
  final queries = <String?>[];
  final List<Product> catalog;

  _CatalogService(this.catalog);

  @override
  Future<List<Product>> list({String? search}) async {
    queries.add(search);
    return catalog
        .where((item) => matchesProductSearch(item, search ?? ''))
        .toList();
  }
}

void main() {
  test(
    'Product preserves API catalog metadata and old payload compatibility',
    () {
      final item = product(
        fields: {
          'display_name': '4 MP Dış Ortam Kamera',
          'offer_description': 'Gece görüşlü PoE kamera',
          'supplier': 'Güde',
          'tags': ['IP', 'PoE'],
          'match_codes': ['DS-2CD', 'CAM01'],
          'list_price': 120,
          'source_image_path': 'assets/product_images/camera.png',
          'source_pdf': 'liste.pdf',
          'source_page': 12,
          'import_source': 'v075',
          'legacy_key': 'camera-1',
        },
      );
      expect(item.catalogName, '4 MP Dış Ortam Kamera');
      expect(item.imagePath, 'assets/product_images/camera.png');
      expect(item.listPrice, 120.0);
      expect(item.toJson(), containsPair('display_name', item.displayName));
      expect(
        item.toJson(),
        containsPair('offer_description', item.offerDescription),
      );
      expect(item.toJson(), containsPair('match_codes', ['DS-2CD', 'CAM01']));
      expect(item.toJson(), containsPair('source_page', 12));
      expect(product().catalogName, 'DS-2CD Kamera');
      expect(product().listPrice, isNull);
      expect(product().imagePath, isNull);
    },
  );

  test('search folds Turkish letters and matches all terms in any order', () {
    final item = product(
      fields: {
        'display_name': 'IŞIKLI DIŞ KAMERA',
        'supplier': 'Güde Teknoloji',
        'offer_description': 'Gece görüşlü, ÇİFT yönlü ses',
        'tags': ['PoE'],
        'match_codes': ['XYZ-42'],
      },
    );
    for (final query in [
      'gude dis kamera',
      'KAMERA dış GÜDE',
      '  cift   goruslu  isikli ',
      'xyz-42 PoE',
    ]) {
      expect(matchesProductSearch(item, query), isTrue, reason: query);
    }
    expect(matchesProductSearch(item, 'kamera alarm'), isFalse);
    expect(matchesProductSearch(item, ''), isTrue);
  });

  test('image paths map only to the three bundled catalog directories', () {
    expect(
      productImageAssetPath('assets/product_images/camera.png'),
      'assets/product_images/camera.png',
    );
    expect(
      productImageAssetPath(r'E:\old\assets\product_images_v073\camera.jpg'),
      'assets/product_images_v073/camera.jpg',
    );
    expect(
      productImageAssetPath('./product_images_v075/camera.webp'),
      'assets/product_images_v075/camera.webp',
    );
    for (final source in [
      null,
      '',
      'https://example.com/assets/product_images/camera.png',
      'file:///assets/product_images/camera.png',
      'assets/product_images/../private.png',
      'assets/product_images/%2e%2e/private.png',
      'assets/branding/logo.png',
      'assets/product_images/camera.svg',
    ]) {
      expect(productImageAssetPath(source), isNull, reason: source);
    }
  });

  test(
    'API search keeps full catalog and ignores out-of-order responses',
    () async {
      final service = _PendingService();
      final provider = ProductProvider(service: service);
      addTearDown(provider.dispose);
      final full = product();
      final initial = provider.load();
      service.requests.single.result.complete([full]);
      await initial;

      final earlier = provider.search('  kamera  ');
      final later = provider.search('poe');
      expect(service.requests[1].search, 'kamera');
      expect(service.requests[2].search, 'poe');
      final latest = product(id: 2);
      service.requests[2].result.complete([latest]);
      await later;
      service.requests[1].result.completeError(Exception('old request'));
      await earlier;
      expect(provider.items, [full]);
      expect(provider.searchItems, [latest]);
      expect(provider.searchError, isNull);
      expect(provider.searching, isFalse);
    },
  );

  test('clearing search invalidates a pending response', () async {
    final service = _PendingService();
    final provider = ProductProvider(service: service);
    addTearDown(provider.dispose);
    final request = provider.search('kamera');
    await provider.search('');
    service.requests.single.result.complete([product()]);
    await request;
    expect(provider.searchQuery, '');
    expect(provider.searchItems, isNull);
    expect(provider.searching, isFalse);
  });

  test(
    'latest full catalog load wins and completion after dispose is safe',
    () async {
      final service = _PendingService();
      final provider = ProductProvider(service: service);
      final earlier = provider.load();
      final later = provider.load();
      final latest = product(id: 2);
      service.requests[1].result.complete([latest]);
      await later;
      service.requests[0].result.complete([product()]);
      await earlier;
      expect(provider.items, [latest]);
      final pending = provider.search('kamera');
      provider.dispose();
      service.requests[2].result.complete([product()]);
      await pending;
    },
  );

  testWidgets(
    'missing image shows placeholder and retains representative label',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProductImage(
            product: product(
              fields: {
                'source_image_path':
                    'assets/product_images/missing-product.png',
                'tags': ['Temsili görsel'],
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
      expect(find.text('Temsili'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'catalog shows metadata on mobile and sends debounced API search',
    (tester) async {
      tester.view.physicalSize = const Size(375, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _CatalogService([
        product(
          fields: {
            'display_name': 'Güde Dış Kamera',
            'offer_description': 'Gece görüşlü kamera',
            'supplier': 'Güde Teknoloji Güvenlik Sistemleri Tedarikçisi',
            'list_price': 120,
            'price_currency': 'TRY',
          },
        ),
      ]);
      final provider = ProductProvider(service: service);
      final auth = AuthProvider();
      addTearDown(provider.dispose);
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ProductProvider>.value(value: provider),
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ],
          child: const MaterialApp(home: ProductsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Güde Dış Kamera'), findsOneWidget);
      expect(find.text('Gece görüşlü kamera'), findsOneWidget);
      expect(find.text('Liste: 120,00 TRY'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), 'KAMERA dis gude');
      await tester.pump(const Duration(milliseconds: 301));
      await tester.pumpAndSettle();
      expect(service.queries.last, 'KAMERA dis gude');
      expect(find.text('Güde Dış Kamera'), findsOneWidget);
      expect(provider.items, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  group('TP-013B.3C4 Product Presentation and Unpriced Tests', () {
    test('Product.presentationCode hides internal pipeline SKU and shows real model', () {
      final p1 = product(
        fields: {
          'name': 'iDS-7216HQHI-M2/S',
          'model_code': 'iDS-7216HQHI-M2/S',
          'sku': 'v075|hikvision|ids-7216hqhi-m2-s|imported',
          'brand': 'Hikvision',
          'display_name': '16 Kanal AcuSense DVR',
        },
      );
      expect(p1.presentationCode, 'iDS-7216HQHI-M2/S');
      expect(p1.presentationCode.contains('v075'), isFalse);

      final p2 = product(
        fields: {
          'name': 'DS-2CE10DF0T-PF',
          'sku': 'v075|hikvision|ds-2ce10df0t-pf|7b594ef5b191',
          'brand': 'Hikvision',
          'display_name': '2 MP ColorVu Analog Kamera',
        },
      );
      expect(p2.presentationCode, 'DS-2CE10DF0T-PF');
      expect(p2.presentationCode.contains('v075'), isFalse);

      final p3 = product(
        fields: {
          'name': 'Standart Kamera',
          'sku': 'CAM-REGULAR-01',
        },
      );
      expect(p3.presentationCode, 'CAM-REGULAR-01');
    });

    test('Unpriced product preserves null listPrice and is not converted to 0', () {
      final unpriced = product(
        fields: {
          'name': 'iDS-7216HQHI-M2/S',
          'list_price': null,
          'service_price_usd': 0,
        },
      );
      expect(unpriced.listPrice, isNull);
    });
  });
}
