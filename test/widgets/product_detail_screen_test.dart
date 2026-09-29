import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/providers/product_provider.dart';
import 'package:teklif_pro/screens/products/product_detail_screen.dart';
import 'package:teklif_pro/services/product_service.dart';

final _hikvision = <String, dynamic>{
  'id': 570,
  'name': 'DS-2CD1023G2-LIUF',
  'model_code': 'DS-2CD1023G2-LIUF',
  'sku': 'v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8',
  'brand': 'Hikvision',
  'display_name': '2MP Fixed Bullet Network Kamera',
  'category': 'Kamera ve Kayıt',
  'created_at': '2026-01-01T12:00:00Z',
};

final _clean = <String, dynamic>{
  'id': 6,
  'name': 'Kamera Montajı',
  'sku': 'CAM-01',
  'created_at': '2026-01-02T12:00:00Z',
};

class _DetailService extends ProductService {
  final List<Map<String, dynamic>> raw;
  final deleted = <int>[];

  _DetailService(this.raw);

  @override
  Future<List<Product>> list({String? search}) async =>
      raw.map(Product.fromJson).toList();

  @override
  Future<void> delete(int id) async => deleted.add(id);
}

Future<_DetailService> _pump(
  WidgetTester tester,
  List<Map<String, dynamic>> raw,
  int id,
) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final service = _DetailService(raw);
  final provider = ProductProvider(service: service);
  addTearDown(provider.dispose);
  final router = GoRouter(
    initialLocation: '/products/$id',
    routes: [
      GoRoute(
        path: '/products',
        builder: (_, _) => const Scaffold(body: Text('KATALOG-SAYFASI')),
      ),
      GoRoute(
        path: '/products/:id',
        builder: (_, s) =>
            ProductDetailScreen(productId: int.parse(s.pathParameters['id']!)),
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

void main() {
  testWidgets('dahili SKU görünmez; başlık Marka · Model, model kodu paneli var', (
    tester,
  ) async {
    await _pump(tester, [_hikvision], 570);

    expect(find.text('Hikvision · DS-2CD1023G2-LIUF'), findsWidgets);
    expect(find.text('Model Kodu'), findsOneWidget);
    expect(find.text('SKU'), findsNothing);
    expect(find.textContaining('v075'), findsNothing);
    expect(find.textContaining('cb26f66cbef8'), findsNothing);
    expect(find.textContaining('|'), findsNothing);
    // Görsel yokken büyük yer tutucu kutusu yok.
    expect(find.byIcon(Icons.image_not_supported_outlined), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('temiz SKU kullanıcıya SKU olarak gösterilir', (tester) async {
    await _pump(tester, [_clean], 6);

    expect(find.text('SKU'), findsNothing); // SKU = model kodu → tek panel
    expect(find.text('Model Kodu'), findsOneWidget);
    expect(find.text('CAM-01'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pasife alma onay ister; sunum etiketi gösterilir, iptalde işlem yok', (
    tester,
  ) async {
    final service = await _pump(tester, [_hikvision], 570);

    await tester.tap(find.text('Pasife Al').first);
    await tester.pumpAndSettle();
    expect(find.text('Ürünü Pasife Al'), findsOneWidget);
    expect(find.textContaining('geçmiş teklifler etkilenmez'), findsOneWidget);
    expect(find.textContaining('v075'), findsNothing);

    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    expect(service.deleted, isEmpty);

    await tester.tap(find.text('Pasife Al').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Pasife Al'),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.deleted, [570]);
    expect(find.text('KATALOG-SAYFASI'), findsOneWidget);
  });
}
