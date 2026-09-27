import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/core/app_theme.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/models/quick_quote.dart';
import 'package:teklif_pro/screens/quotes/widgets/quick_quote_dialog.dart';
import 'package:teklif_pro/services/quick_quote_service.dart';

Product _product({
  String currency = 'USD',
  int id = 9,
  String name = 'IP Kamera',
  String sku = 'CAM-4MP',
  String? imagePath,
}) => Product(
  id: id,
  name: name,
  sku: sku,
  productType: 'inventory',
  unit: 'Adet',
  servicePriceUsd: 90,
  sitePriceUsd: 90,
  listPrice: 120,
  priceCurrency: currency,
  vatRate: 20,
  trackInventory: true,
  stockQuantity: 0,
  reorderLevel: 0,
  isActive: true,
  offerDescription: '4 MP PoE kamera',
  imagePath: imagePath,
  createdAt: DateTime(2026),
);

class _Service extends QuickQuoteService {
  final Product product;
  Map<String, dynamic>? input;
  bool fail = false;
  Completer<QuickQuotePreview>? pending;
  _Service({String currency = 'USD'}) : product = _product(currency: currency);

  @override
  Future<List<QuickQuoteTemplate>> templates() async => [
    const QuickQuoteTemplate(
      id: 'IP_CAMERA',
      name: 'IP Kamera Sistemi',
      category: 'Kamera',
      supportsPoe: true,
      supportsStorage: true,
    ),
  ];

  @override
  Future<QuickQuotePreview> preview(Map<String, dynamic> input) async {
    this.input = input;
    if (fail) throw Exception('Bağlantı hatası');
    if (pending != null) return pending!.future;
    return result;
  }

  QuickQuotePreview get result => QuickQuotePreview(
    title: 'IP Kamera Sistemi',
    summary: {
      'requested_days': 30,
      'effective_days': 22.5,
      'storage_tb': 2.68,
      'disk_count': 1,
      'network_mbps': 12,
      'switch_speed_mbps': 100,
      'switch_count': 1,
    },
    warnings: [],
    lines: [
      QuickQuoteLine(
        key: 'camera',
        label: 'IP kamera',
        quantity: 4,
        unit: 'Adet',
        candidates: [product],
        recommendedProductId: product.id,
      ),
    ],
  );
}

Future<void> _open(
  WidgetTester tester,
  QuickQuoteService service,
  ValueChanged<QuickQuoteDraft?> onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              onResult(
                await showDialog<QuickQuoteDraft>(
                  context: context,
                  builder: (_) => QuickQuoteDialog(service: service),
                ),
              );
            },
            child: const Text('Aç'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Aç'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'uses v079 inputs and returns catalog-priced draft without saving',
    (tester) async {
      final service = _Service();
      QuickQuoteDraft? result;
      await _open(tester, service, (r) => result = r);
      await tester.enterText(find.byKey(const ValueKey('camera_qty')), '13');
      await tester.tap(find.text('Hesapla ve ürün seç'));
      await tester.pumpAndSettle();
      expect(service.input!['camera_qty'], 13);
      expect(service.input!['recording_days'], 30);
      expect(service.input!['recording_ratio'], 1);
      expect(find.textContaining('yaklaşık 30 gün'), findsOneWidget);
      await tester.tap(find.text('Teklife ekle'));
      await tester.pumpAndSettle();
      expect(result!.items.single.unitPriceUsd, 120);
      expect(result!.items.single.product!.sku, 'CAM-4MP');
      expect(result!.items.single.description, contains('4 MP PoE kamera'));
      expect(result!.customerNote, contains('Tahmini kayıt süresi'));
      expect(result!.customerNote, contains('yaklaşık 30 gün'));
    },
  );

  testWidgets('foreign catalog currency is never silently treated as USD', (
    tester,
  ) async {
    QuickQuoteDraft? result;
    await _open(tester, _Service(currency: 'EUR'), (r) => result = r);
    await tester.tap(find.text('Hesapla ve ürün seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teklife ekle'));
    await tester.pumpAndSettle();
    expect(result!.items.single.unitPriceUsd, 0);
    expect(result!.items.single.product!.priceCurrency, 'EUR');
    expect(result!.items.single.priceCurrency, 'EUR');
    expect(
      result!.items.single.sourceListPrice,
      _product(currency: 'EUR').listPrice ??
          _product(currency: 'EUR').servicePriceUsd,
    );
  });

  testWidgets('rejects invalid quantities before request', (tester) async {
    final service = _Service();
    await _open(tester, service, (_) {});
    await tester.enterText(find.byKey(const ValueKey('camera_qty')), '-2');
    await tester.tap(find.text('Hesapla ve ürün seç'));
    await tester.pumpAndSettle();
    expect(service.input, isNull);
    expect(find.textContaining('tam sayı girin.'), findsOneWidget);
  });

  testWidgets(
    'small viewport can scroll and close during an in-flight request',
    (tester) async {
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _Service()..pending = Completer<QuickQuotePreview>();
      await _open(tester, service, (_) {});
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Hesapla ve ürün seç'));
      await tester.pump();
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();
      service.pending!.complete(service.result);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Hızlı Teklif'), findsNothing);
    },
  );

  testWidgets('failed preview stays editable and supports retry', (
    tester,
  ) async {
    final service = _Service()..fail = true;
    await _open(tester, service, (_) {});
    await tester.tap(find.text('Hesapla ve ürün seç'));
    await tester.pumpAndSettle();
    expect(find.text('Hesapla ve ürün seç'), findsOneWidget);
    service.fail = false;
    await tester.tap(find.text('Hesapla ve ürün seç'));
    await tester.pumpAndSettle();
    expect(find.text('Teklife ekle'), findsOneWidget);
  });

  testWidgets(
    'switching template to one without PoE does not throw null check error',
    (tester) async {
      final service = _MultiTemplateService();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showQuickQuoteDialog(context, service: service),
                child: const Text('Aç'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Aç'));
      await tester.pumpAndSettle();

      expect(find.text('PoE switch ekle'), findsOneWidget);

      // Switch to ANALOG_CAMERA (which has supportsPoe = false)
      await tester.tap(find.text('IP Kamera Sistemi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Analog Kamera Sistemi').last);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('PoE switch ekle'), findsNothing);
    },
  );

  test(
    'QuickQuoteTemplate and Preview decode dynamic maps without cast error',
    () {
      final dynamicMap = <dynamic, dynamic>{
        'template_id': 'IP_CAMERA',
        'display_name': 'IP Kamera Sistemi',
        'category': 'Kamera',
        'supports_poe': true,
        'supports_storage': true,
      };
      final template = QuickQuoteTemplate.fromJson(
        Map<String, dynamic>.from(dynamicMap),
      );
      expect(template.id, 'IP_CAMERA');
      expect(template.supportsPoe, isTrue);

      final dynamicPreview = <dynamic, dynamic>{
        'title': 'Test Önizleme',
        'summary': <dynamic, dynamic>{'disk_count': 1},
        'warnings': <dynamic>['Uyarı'],
        'lines': <dynamic>[
          <dynamic, dynamic>{
            'key': 'cam',
            'label': 'Kamera',
            'quantity': 2,
            'unit': 'Adet',
            'candidates': <dynamic>[],
          },
        ],
      };
      final preview = QuickQuotePreview.fromJson(
        Map<String, dynamic>.from(dynamicPreview),
      );
      expect(preview.title, 'Test Önizleme');
      expect(preview.lines.length, 1);
    },
  );

  testWidgets(
    'unpriced product shows warning text and prevents silent zero price until entered',
    (tester) async {
      final unpricedProduct = Product(
        id: 99,
        name: 'Fiyatsız Kamera',
        sku: 'CAM-NO-PRICE',
        productType: 'inventory',
        unit: 'Adet',
        servicePriceUsd: 0,
        sitePriceUsd: 0,
        listPrice: null,
        priceCurrency: 'USD',
        vatRate: 20,
        trackInventory: true,
        stockQuantity: 0,
        reorderLevel: 0,
        isActive: true,
        offerDescription: 'Katalog fiyatı olmayan kamera',
        createdAt: DateTime(2026),
      );
      final service = _CustomProductService(unpricedProduct);
      QuickQuoteDraft? result;
      await _open(tester, service, (r) => result = r);
      await tester.tap(find.text('Hesapla ve ürün seç'));
      await tester.pumpAndSettle();

      // listPrice=null/0 ürün seçilebilir; fiyat alanı sessizce 0 olmaz.
      final priceField = find.byKey(const ValueKey('price_camera'));
      expect(
        tester.widget<TextFormField>(priceField).controller!.text,
        isEmpty,
      );
      expect(find.text('Fiyat gerekli'), findsOneWidget);

      // Boş fiyatla teklif taslağı oluşmaz
      await tester.tap(find.text('Teklife ekle'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.textContaining('Fiyat gerekli'), findsWidgets);

      // 0 fiyatla taslak oluşmaz
      await tester.enterText(priceField, '0');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Teklife ekle'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.textContaining('Fiyat gerekli'), findsWidgets);

      // Pozitif manuel fiyat girildiğinde taslak oluşur
      await tester.enterText(priceField, '185');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Teklife ekle'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      // Draft item fiyatı girilen değerle aynıdır
      expect(result!.items.single.unitPriceUsd, 185);
      expect(result!.items.single.sourceListPrice, 185);
    },
  );

  testWidgets(
    'image column is absent for null image and follows model selection',
    (tester) async {
      final withoutImage = _product(
        id: 1,
        name: 'Görselsiz Kamera',
        sku: 'CAM-NO-IMAGE',
      );
      final withImage = _product(
        id: 2,
        name: 'DS-2CD1027G3-LIUF',
        sku: 'DS-2CD1027G3-LIUF',
        imagePath:
            'assets/product_images_v075/Hikvision_DS-2CD1027G2H-LIUF_p1_r12.png',
      );
      await _open(tester, _ImageService([withoutImage, withImage]), (_) {});
      await tester.tap(find.text('Hesapla ve ürün seç'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('image_camera_1')), findsNothing);
      expect(find.text('Ürün görseli bulunmuyor'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('camera_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('DS-2CD1027G3-LIUF').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('image_camera_2')), findsOneWidget);
      expect(find.textContaining('DS-2CD1027G3-LIUF'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}

class _CustomProductService extends QuickQuoteService {
  final Product product;
  _CustomProductService(this.product);

  @override
  Future<List<QuickQuoteTemplate>> templates() async => [
    const QuickQuoteTemplate(
      id: 'IP_CAMERA',
      name: 'IP Kamera Sistemi',
      category: 'Kamera',
      supportsPoe: true,
      supportsStorage: true,
    ),
  ];

  @override
  Future<QuickQuotePreview> preview(Map<String, dynamic> input) async =>
      QuickQuotePreview(
        title: 'IP Kamera Sistemi',
        summary: {
          'requested_days': 30,
          'effective_days': 22.5,
          'storage_tb': 2.0,
          'disk_count': 1,
          'network_mbps': 8,
          'switch_speed_mbps': 100,
          'switch_count': 1,
        },
        warnings: [],
        lines: [
          QuickQuoteLine(
            key: 'camera',
            label: 'IP kamera',
            quantity: 2,
            unit: 'Adet',
            candidates: [product],
            recommendedProductId: product.id,
          ),
        ],
      );
}

class _ImageService extends QuickQuoteService {
  final List<Product> products;
  _ImageService(this.products);

  @override
  Future<List<QuickQuoteTemplate>> templates() async => const [
    QuickQuoteTemplate(
      id: 'IP_CAMERA',
      name: 'IP Kamera Sistemi',
      category: 'Kamera',
      supportsPoe: true,
      supportsStorage: true,
    ),
  ];

  @override
  Future<QuickQuotePreview> preview(Map<String, dynamic> input) async =>
      QuickQuotePreview(
        title: 'IP Kamera Sistemi',
        summary: const {
          'requested_days': 30,
          'effective_days': 30,
          'storage_tb': 1.0,
          'disk_count': 1,
          'network_mbps': 4,
          'switch_speed_mbps': 100,
          'switch_count': 1,
        },
        warnings: const [],
        lines: [
          QuickQuoteLine(
            key: 'camera',
            label: 'IP Kamera',
            quantity: 4,
            unit: 'Adet',
            candidates: products,
            recommendedProductId: products.first.id,
          ),
        ],
      );
}

class _MultiTemplateService extends QuickQuoteService {
  @override
  Future<List<QuickQuoteTemplate>> templates() async => const [
    QuickQuoteTemplate(
      id: 'IP_CAMERA',
      name: 'IP Kamera Sistemi',
      category: 'Kamera',
      supportsPoe: true,
      supportsStorage: true,
    ),
    QuickQuoteTemplate(
      id: 'ANALOG_CAMERA',
      name: 'Analog Kamera Sistemi',
      category: 'Kamera',
      supportsPoe: false,
      supportsStorage: true,
    ),
  ];
}
