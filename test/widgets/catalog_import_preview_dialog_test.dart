import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/screens/products/widgets/catalog_import_preview_dialog.dart';

void main() {
  final sampleReport = {
    'total_rows': 4,
    'eklenecek_count': 1,
    'guncellenecek_count': 1,
    'atlanacak_count': 1,
    'hatali_count': 1,
    'cakisan_count': 0,
    'rows': [
      {
        'row_number': 2,
        'status': 'EKLENECEK',
        'sku': 'NEW-CAM-01',
        'name': 'Yeni IP Bullet Kamera',
        'category': 'Kamera',
        'brand': 'Dahua',
        'old_price': null,
        'new_price': 95.0,
        'currency': 'USD',
        'changes': ['Yeni ürün olarak kataloğa eklenecek'],
        'error_message': null,
        'payload': {'sku': 'NEW-CAM-01', 'name': 'Yeni IP Bullet Kamera'},
      },
      {
        'row_number': 3,
        'status': 'GÜNCELLENECEK',
        'sku': 'EXIST-CAM-02',
        'name': 'Mevcut Dome Kamera',
        'category': 'Kamera',
        'brand': 'Hikvision',
        'old_price': 100.0,
        'new_price': 120.0,
        'currency': 'USD',
        'changes': ['Liste Fiyatı: 100.00 -> 120.00'],
        'error_message': null,
        'payload': {'sku': 'EXIST-CAM-02', 'name': 'Mevcut Dome Kamera'},
      },
      {
        'row_number': 4,
        'status': 'ATLANACAK',
        'sku': 'SAME-CAM-03',
        'name': 'Aynı Kalan Kamera',
        'category': 'Kamera',
        'brand': 'Tiandy',
        'old_price': 75.0,
        'new_price': 75.0,
        'currency': 'USD',
        'changes': [],
        'error_message': null,
        'payload': {'sku': 'SAME-CAM-03'},
      },
      {
        'row_number': 5,
        'status': 'HATALI',
        'sku': 'ERR-04',
        'name': 'Modeli Olmayan Satır',
        'category': '',
        'brand': '',
        'old_price': null,
        'new_price': null,
        'currency': 'USD',
        'changes': [],
        'error_message': 'Kategori (Ana Bölüm) boş',
        'payload': {},
      },
    ],
  };

  testWidgets('CatalogImportPreviewDialog displays badges, filters, and items correctly', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogImportPreviewDialog(
            previewReport: sampleReport,
            filename: 'test_katalog.xlsx',
          ),
        ),
      ),
    );


    // Verify Title and Subtitle
    expect(find.text('Katalog Excel İçe Aktarma Önizlemesi'), findsOneWidget);
    expect(find.textContaining('test_katalog.xlsx'), findsOneWidget);

    // Verify Summary Badges
    expect(find.text('Eklenecek: 1'), findsOneWidget);
    expect(find.text('Güncellenecek: 1'), findsOneWidget);
    expect(find.text('Atlanacak (Aynı): 1'), findsOneWidget);
    expect(find.text('Hatalı: 1'), findsOneWidget);

    // Verify Initial Rows in List (All 4 rows)
    expect(find.text('NEW-CAM-01'), findsOneWidget);
    expect(find.text('EXIST-CAM-02'), findsOneWidget);
    expect(find.text('SAME-CAM-03'), findsOneWidget);
    expect(find.text('ERR-04'), findsOneWidget);

    // Verify Price comparison text
    expect(find.text('100.00 USD → 120.00 USD'), findsOneWidget);
    expect(find.text('95.00 USD'), findsOneWidget);
    expect(find.text('Kategori (Ana Bölüm) boş'), findsOneWidget);

    // Verify Action button label with count of actionable items (1 new + 1 updated = 2)
    expect(find.text('Onayla ve Kataloğa Aktar (2)'), findsOneWidget);

    // Test Filter: tap on "Eklenecek" filter chip
    await tester.tap(find.widgetWithText(ChoiceChip, 'Eklenecek (1)'));
    await tester.pumpAndSettle();

    // Now only NEW-CAM-01 should be visible
    expect(find.text('NEW-CAM-01'), findsOneWidget);
    expect(find.text('EXIST-CAM-02'), findsNothing);
    expect(find.text('SAME-CAM-03'), findsNothing);
    expect(find.text('ERR-04'), findsNothing);

    // Tap on "Sorunlu" filter chip
    await tester.tap(find.widgetWithText(ChoiceChip, 'Sorunlu (1)'));
    await tester.pumpAndSettle();

    expect(find.text('ERR-04'), findsOneWidget);
    expect(find.text('NEW-CAM-01'), findsNothing);
  });
}
