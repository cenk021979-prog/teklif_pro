// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/models/product.dart';
import 'package:teklif_pro/services/product_excel_service.dart';

Product _testProduct({
  int id = 1,
  String sku = 'CAM-001',
  String name = 'Test Kamera <4MP> & "Gece Görüş"',
  String? category = 'Kamera',
  String? subCategory = 'IP',
  String? deviceType = 'Bullet',
  String? brand = 'Hikvision',
  double? listPrice = 125.50,
  String priceCurrency = 'USD',
  String? displayName,
  String? offerDescription = 'Teklif için kısa açıklama & özellikler',
  double vatRate = 20.0,
  double stockQuantity = 15.0,
  bool isActive = true,
  List<String>? tags = const ['IP', 'PoE', '4MP'],
  List<String>? matchCodes = const ['CAM01', 'DS-2CD'],
}) {
  return Product(
    id: id,
    name: name,
    productType: 'inventory',
    sku: sku,
    barcode: '868000000001',
    category: category,
    subCategory: subCategory,
    deviceType: deviceType,
    technology: 'IP',
    brand: brand,
    displayName: displayName,
    offerDescription: offerDescription,
    supplier: 'Güde Tedarik',
    tags: tags,
    matchCodes: matchCodes,
    listPrice: listPrice,
    unit: 'Adet',
    servicePriceUsd: 100.0,
    sitePriceUsd: 125.0,
    priceCurrency: priceCurrency,
    vatRate: vatRate,
    trackInventory: true,
    stockQuantity: stockQuantity,
    reorderLevel: 5.0,
    description: 'Ayrıntılı teknik açıklama: 4MP 1/2.8" CMOS & IR 30m',
    isActive: isActive,
    createdAt: DateTime(2026, 1, 1),
  );
}

void main() {
  group('ProductExcelService', () {
    test('safeCatalogFileName formats valid sanitized file names', () {
      final defaultName = ProductExcelService.safeCatalogFileName();
      expect(defaultName.startsWith('TeklifPro_Urun_Katalogu_'), isTrue);
      expect(defaultName.endsWith('.xlsx'), isTrue);

      final filteredName = ProductExcelService.safeCatalogFileName(
        isFiltered: true,
        count: 42,
      );
      expect(filteredName.contains('Filtrelenmis_42_Urun'), isTrue);
      expect(filteredName.endsWith('.xlsx'), isTrue);
    });

    test('buildTemplateXlsx generates a valid OpenXML archive with v0.7.9 headers', () {
      final bytes = ProductExcelService.buildTemplateXlsx();
      expect(bytes, isNotEmpty);

      // Verify ZIP archive contents
      final archive = ZipDecoder().decodeBytes(bytes);
      final fileNames = archive.files.map((f) => f.name).toSet();

      expect(fileNames.contains('[Content_Types].xml'), isTrue);
      expect(fileNames.contains('_rels/.rels'), isTrue);
      expect(fileNames.contains('xl/workbook.xml'), isTrue);
      expect(fileNames.contains('xl/styles.xml'), isTrue);
      expect(fileNames.contains('xl/worksheets/sheet1.xml'), isTrue);

      // Verify worksheet contains template headers
      final sheetFile = archive.findFile('xl/worksheets/sheet1.xml');
      expect(sheetFile, isNotNull);
      final sheetXml = utf8.decode(sheetFile!.content as List<int>);

      for (final header in ProductExcelService.templateHeaders) {
        expect(sheetXml.contains(header), isTrue, reason: 'Template missing header: $header');
      }

      // Verify sample row content and note
      expect(sheetXml.contains('Hikvision'), isTrue);
      expect(sheetXml.contains('DS-2CDxxxx'), isTrue);
      expect(sheetXml.contains('NOT: Resim sütunu opsiyoneldir'), isTrue);
    });

    test('buildCatalogXlsx generates valid OpenXML archive with product data and XML escaping', () {
      final products = [
        _testProduct(id: 1, sku: 'CAM-001', name: 'IP Kamera & Lens <3.6mm>'),
        _testProduct(
          id: 2,
          sku: 'NVR-001',
          name: '16 Kanal NVR',
          category: 'Kayıt Cihazı',
          subCategory: 'NVR',
          brand: 'Dahua',
          listPrice: 350.0,
          priceCurrency: 'EUR',
          isActive: false,
        ),
      ];

      final bytes = ProductExcelService.buildCatalogXlsx(
        products: products,
        companyName: 'Test Güvenlik A.Ş.',
        subtitle: 'Özel Test Kataloğu',
      );
      expect(bytes, isNotEmpty);

      final archive = ZipDecoder().decodeBytes(bytes);
      final sheetFile = archive.findFile('xl/worksheets/sheet1.xml');
      expect(sheetFile, isNotNull);
      final sheetXml = utf8.decode(sheetFile!.content as List<int>);

      // Verify company title and subtitle
      expect(sheetXml.contains('Test Güvenlik A.Ş.'), isTrue);
      expect(sheetXml.contains('Özel Test Kataloğu'), isTrue);

      // Verify catalog headers
      for (final header in ProductExcelService.catalogHeaders) {
        expect(sheetXml.contains(header), isTrue, reason: 'Catalog missing header: $header');
      }

      // Verify product data
      expect(sheetXml.contains('CAM-001'), isTrue);
      expect(sheetXml.contains('NVR-001'), isTrue);
      expect(sheetXml.contains('Dahua'), isTrue);
      expect(sheetXml.contains('EUR'), isTrue);
      expect(sheetXml.contains('USD'), isTrue);
      expect(sheetXml.contains('Aktif'), isTrue);
      expect(sheetXml.contains('Pasif'), isTrue);

      // Verify XML special characters were escaped properly (& -> &amp;, < -> &lt;)
      expect(sheetXml.contains('&amp;'), isTrue);
      expect(sheetXml.contains('&lt;3.6mm&gt;'), isTrue);
      // Raw unescaped should not exist in text nodes
      expect(sheetXml.contains('<3.6mm>'), isFalse);
    });
  });
}
