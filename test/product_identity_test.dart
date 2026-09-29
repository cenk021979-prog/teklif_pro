import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/core/local_product_image_store.dart';
import 'package:teklif_pro/core/local_product_image_store_io.dart';
import 'package:teklif_pro/core/product_image_path.dart';
import 'package:teklif_pro/core/product_search.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/widgets/products/product_image.dart';

Product product(Map<String, dynamic> fields) => Product.fromJson({
  'id': 7,
  'name': 'Ürün',
  'sku': 'X',
  'created_at': '2026-01-01T12:00:00Z',
  ...fields,
});

/// Gerçek katalogdaki (`seed`, `v075`) dahili anahtar biçimleri.
final _leakyProducts = <Product>[
  product({
    'name': 'AE-DC2018-D1',
    'sku': 'seed|hikvision|ae-dc2018-d1|82bf921d2f7d',
    'brand': 'Hikvision',
  }),
  product({
    'name': 'DS-2CD1023G2-LIUF',
    'sku': 'v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8',
    'brand': 'Hikvision',
    'display_name': '2MP Fixed Bullet Network Kamera',
  }),
  product({
    'name': 'v075|hikvision|xyz|33275b65d9c9',
    'sku': 'v075|hikvision|33275b65d9c9|33275b65d9c9',
    'brand': 'Hikvision',
  }),
  product({
    'name': 'imported|abc',
    'sku': 'imported|abc|0123456789abcdef0123456789abcdef',
    'brand': 'v075',
  }),
  product({
    'name': 'seed|hikvision|82bf921d2f7d|82bf921d2f7d',
    'sku': 'seed|hikvision|82bf921d2f7d|82bf921d2f7d',
  }),
  product({
    'name': 'DS-7608NI-Q2/8P',
    'model_code': 'v075|hikvision|ds-7608ni-q2-8p|abc123def456',
    'sku': 'v075|hikvision|ds-7608ni-q2-8p|abc123def456',
    'brand': 'Hikvision',
  }),
];

void main() {
  group('Marka · Model · Kısa ad', () {
    test('katalog satırı ve seçim etiketi marka + model + kısa ad üretir', () {
      final p = product({
        'name': 'DS-2CD1023G2-LIUF',
        'model_code': 'DS-2CD1023G2-LIUF', // API türetimi
        'sku': 'v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8',
        'brand': 'Hikvision',
        'display_name': '2 MP Bullet IP Kamera',
      });

      expect(p.catalogHeadline, 'Hikvision · DS-2CD1023G2-LIUF');
      expect(p.catalogSubtitle, '2 MP Bullet IP Kamera');
      expect(
        p.selectionLabel,
        'Hikvision · DS-2CD1023G2-LIUF · 2 MP Bullet IP Kamera',
      );
    });

    test('kısa ad modelle aynıysa tekrar edilmez', () {
      final p = product({
        'name': 'AE-DC2018-D1',
        'model_code': 'AE-DC2018-D1',
        'sku': 'seed|hikvision|ae-dc2018-d1|82bf921d2f7d',
        'brand': 'Hikvision',
      });

      expect(p.catalogHeadline, 'Hikvision · AE-DC2018-D1');
      expect(p.catalogSubtitle, isEmpty);
      expect(p.selectionLabel, 'Hikvision · AE-DC2018-D1');
    });

    test('API model_code yokken dahili seed/v075 SKU\'dan güvenli model çıkarır', () {
      final seed = product({
        'name': 'AE-DC2018-D1',
        'sku': 'seed|hikvision|ae-dc2018-d1|82bf921d2f7d',
        'brand': 'Hikvision',
      });
      // Eskiden "SEED" döndürüyordu.
      expect(seed.presentationCode, 'AE-DC2018-D1');
      expect(seed.selectionLabel, 'Hikvision · AE-DC2018-D1');
    });

    test('model olmayan ürün güvenli fallback kullanır (temiz SKU / ad)', () {
      final clean = product({'name': 'Kamera Montajı', 'sku': 'PRD-1A2B3C4D'});
      expect(clean.catalogHeadline, 'PRD-1A2B3C4D');
      expect(clean.catalogSubtitle, 'Kamera Montajı');

      final onlyName = product({'name': 'Kablo Çekimi', 'sku': ''});
      expect(onlyName.catalogHeadline, 'Kablo Çekimi');
      expect(onlyName.catalogSubtitle, isEmpty);
      expect(onlyName.selectionLabel, 'Kablo Çekimi');
    });

    test('hiçbir etiket/fallback dahili SKU veya hash sızdırmaz', () {
      final hash = RegExp(r'[a-f0-9]{12,}', caseSensitive: false);
      for (final p in _leakyProducts) {
        final texts = [
          p.presentationCode,
          p.catalogName,
          p.catalogHeadline,
          p.catalogSubtitle,
          p.selectionLabel,
          p.displaySku,
        ];
        for (final text in texts) {
          expect(text.contains('|'), isFalse, reason: '${p.sku} → "$text"');
          expect(text.toLowerCase().contains('v075'), isFalse, reason: text);
          expect(text.toLowerCase().contains('seed'), isFalse, reason: text);
          expect(text.toLowerCase().contains('imported'), isFalse, reason: text);
          expect(hash.hasMatch(text), isFalse, reason: text);
        }
        expect(p.hasInternalSku, isTrue);
        expect(p.displaySku, isEmpty);
        expect(p.catalogHeadline, isNotEmpty);
      }
    });

    test('tamamen dahili kimlikli ürün "Ürün #id" ile güvenli görünür', () {
      final p = _leakyProducts[4]; // name & sku yalnız dahili
      expect(p.catalogHeadline, 'Ürün #7');
      expect(p.selectionLabel, 'Ürün #7');
    });

    test('temiz SKU kullanıcıya gösterilebilir', () {
      final p = product({'name': 'Kamera', 'sku': 'CAM-01'});
      expect(p.hasInternalSku, isFalse);
      expect(p.displaySku, 'CAM-01');
    });
  });

  group('Katalog araması', () {
    final target = product({
      'name': 'DS-2CD1023G2-LIUF',
      'model_code': 'DS-2CD1023G2-LIUF',
      'sku': 'v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8',
      'brand': 'Hikvision',
      'display_name': '2MP Fixed Bullet Network Kamera',
      'category': 'Kamera ve Kayıt',
      'sub_category': 'IP',
      'device_type': 'Bullet',
    });

    test('model kodu, marka, ad, tip ve kategoriyle bulunur', () {
      for (final query in [
        '1023',
        'DS-2CD1023G2-LIUF',
        'ds-2cd1023g2-liuf',
        'Hikvision',
        '2 MP',
        'Bullet',
        'kamera bullet',
        'Kamera ve Kayıt',
        'HIKVISION liuf',
      ]) {
        expect(matchesProductSearch(target, query), isTrue, reason: query);
      }
    });

    test('alakasız sorgu bulmaz; dahili hash aranabilir ama gerekmez', () {
      expect(matchesProductSearch(target, 'DS-9999'), isFalse);
      expect(matchesProductSearch(target, 'alarm paneli'), isFalse);
      // Kullanıcının dahili anahtarı bilmesi gerekmez; model yeterli.
      expect(matchesProductSearch(target, 'DS-2CD1023G2-LIUF'), isTrue);
    });

    test('API model_code olmasa da sunum kodundan bulunur', () {
      final seed = product({
        'name': 'AE-DC2018-D1',
        'sku': 'seed|hikvision|ae-dc2018-d1|82bf921d2f7d',
        'brand': 'Hikvision',
      });
      expect(matchesProductSearch(seed, 'AE-DC2018-D1'), isTrue);
      expect(matchesProductSearch(seed, 'hikvision dc2018'), isTrue);
    });
  });

  group('Görsel referansı ve yerel depo', () {
    test('local: referansı yalnız güvenli dosya adına çözülür', () {
      expect(productLocalImageName('local:u1abc.png'), 'u1abc.png');
      expect(productLocalImageName(' local:U1-abc_2.JPG '), 'U1-abc_2.JPG');
      for (final bad in [
        null,
        '',
        'u1abc.png',
        'local:',
        'local:../x.png',
        'local:..\\x.png',
        'local:sub/x.png',
        'local:C:\\x.png',
        'local:x.svg',
        'local:x.png.exe',
        'local:.png',
        'file:///x.png',
        'assets/product_images/x.png',
      ]) {
        expect(productLocalImageName(bad), isNull, reason: '$bad');
      }
      // Eski asset eşleyici local: referansını asla dosya yolu sanmaz.
      expect(productImageAssetPath('local:u1abc.png'), isNull);
    });

    test('dosya imzası doğrulanır; uzantıya ve ada güvenilmez', () {
      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
      final jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2]);
      final webp = Uint8List.fromList([
        ...'RIFF'.codeUnits,
        0, 0, 0, 0,
        ...'WEBP'.codeUnits,
        1,
      ]);
      expect(validatedImageExtension('a.exe', png), 'png');
      expect(validatedImageExtension('a.png', jpg), 'jpg');
      expect(validatedImageExtension('a', webp), 'webp');

      expect(
        () => validatedImageExtension('a.png', Uint8List.fromList([1, 2, 3])),
        throwsA(isA<ProductImageException>()),
      );
      expect(
        () => validatedImageExtension('a.png', Uint8List(0)),
        throwsA(isA<ProductImageException>()),
      );
      expect(
        () => validatedImageExtension(
          'a.png',
          Uint8List(ProductImageStore.maxBytes + 1)..[0] = 0x89,
        ),
        throwsA(isA<ProductImageException>()),
      );
    });

    test('depo görseli güvenli klasöre yazar; ref ile geri okunur', () async {
      final dir = await Directory.systemTemp.createTemp('tp016_images_');
      addTearDown(() => dir.delete(recursive: true));
      final store = IoProductImageStore(directory: dir);
      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 9, 9, 9]);

      final ref = await store.saveBytes('../../evil name.png', png);

      final name = productLocalImageName(ref);
      expect(name, isNotNull, reason: ref);
      expect(File('${dir.path}${Platform.pathSeparator}$name').existsSync(), isTrue);
      expect(dir.listSync(), hasLength(1));
      expect(store.providerFor(ref), isA<FileImage>());
      // Yol gezinmesi / eksik dosya / geçersiz ref → null
      expect(store.providerFor('local:../secret.png'), isNull);
      expect(store.providerFor('local:missing.png'), isNull);
      expect(store.providerFor('assets/product_images/x.png'), isNull);
    });

    test('özel görsel katalog orijinalinin önüne geçer; dosya yoksa geri düşer', () async {
      final dir = await Directory.systemTemp.createTemp('tp016_images_');
      addTearDown(() => dir.delete(recursive: true));
      final store = IoProductImageStore(directory: dir);
      final ref = await store.saveBytes(
        'x.png',
        Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1]),
      );
      final p = product({
        'name': 'Kamera',
        'sku': 'CAM-01',
        'source_image_path': 'assets/product_images/camera.png',
        'image_url': ref,
      });

      expect(
        resolveProductImage(productImageSources(p), store: store),
        isA<FileImage>(),
      );

      // Yerel dosya kaybolursa (ör. başka makine) katalog orijinaline dönülür.
      File(
        '${dir.path}${Platform.pathSeparator}${productLocalImageName(ref)}',
      ).deleteSync();
      final fallback = resolveProductImage(productImageSources(p), store: store);
      expect(fallback, isA<AssetImage>());
      expect((fallback as AssetImage).assetName, 'assets/product_images/camera.png');
    });
  });
}
