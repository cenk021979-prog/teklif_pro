// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';

import '../core/branding.dart';
import '../models/product.dart';

class ProductExcelService {
  static final DateFormat _dateFormat = DateFormat('dd.MM.yyyy HH:mm');

  /// v0.7.9 standard import template headers
  static const List<String> templateHeaders = [
    'Ana Bölüm',
    'Marka',
    'Sistem',
    'Ürün Tipi',
    'Model',
    'Kullanıcı Dostu Ad',
    'Açıklama',
    'Tedarikçi',
    'Fiyat',
    'Para Birimi',
    'Etiketler',
    'Teklif Kısa Açıklaması',
    'Resim',
  ];

  /// Standard catalog export headers
  static const List<String> catalogHeaders = [
    'Sıra',
    'Kategori',
    'Alt Kategori',
    'Cihaz Tipi',
    'Marka',
    'Ürün Kodu / Model',
    'Barkod',
    'Kullanıcı Dostu Ad',
    'Teklif Kısa Açıklaması',
    'Açıklama / Teknik Detay',
    'Tedarikçi',
    'Birim',
    'Liste Fiyatı',
    'Para Birimi',
    'KDV (%)',
    'Stok Miktarı',
    'Durum',
    'Etiketler',
    'Eşleştirme Kodları',
  ];

  static String safeCatalogFileName({bool isFiltered = false, int count = 0}) {
    final now = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    if (isFiltered) {
      return 'TeklifPro_Urun_Katalogu_Filtrelenmis_${count}_Urun_$now.xlsx';
    }
    return 'TeklifPro_Urun_Katalogu_$now.xlsx';
  }

  static const String templateFileName =
      'GudeTeklif_Urun_Aktarim_Sablonu.xlsx';

  /// Generates a standard Excel (.xlsx) catalog file for the given products.
  static Uint8List buildCatalogXlsx({
    required List<Product> products,
    String? companyName,
    String? subtitle,
  }) {
    final sheetXml = _generateCatalogSheetXml(
      products: products,
      companyName: companyName,
      subtitle: subtitle,
    );

    return _packageWorkbook(sheetXml);
  }

  /// Generates a standard v0.7.9 product import template (.xlsx) with sample data.
  static Uint8List buildTemplateXlsx() {
    final sheetXml = _generateTemplateSheetXml();
    return _packageWorkbook(sheetXml);
  }

  static Uint8List _packageWorkbook(String sheetXml) {
    final archive = Archive();

    void addFile(String name, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addFile('[Content_Types].xml', _contentTypesXml);
    addFile('_rels/.rels', _rootRelsXml);
    addFile('xl/workbook.xml', _workbookXml);
    addFile('xl/_rels/workbook.xml.rels', _workbookRelsXml);
    addFile('xl/styles.xml', _stylesXml);
    addFile('xl/worksheets/sheet1.xml', sheetXml);

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static String _generateCatalogSheetXml({
    required List<Product> products,
    String? companyName,
    String? subtitle,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
    );

    // Column widths:
    // A:8, B:18, C:18, D:16, E:16, F:22, G:18, H:30, I:35, J:45, K:18, L:10, M:14, N:12, O:10, P:12, Q:12, R:25, S:25
    buffer.writeln('<cols>');
    final widths = [8.0, 18.0, 18.0, 16.0, 16.0, 22.0, 18.0, 30.0, 35.0, 45.0, 18.0, 10.0, 14.0, 12.0, 10.0, 12.0, 12.0, 25.0, 25.0];
    for (var i = 0; i < widths.length; i++) {
      final colNum = i + 1;
      buffer.writeln(
        '  <col min="$colNum" max="$colNum" width="${widths[i]}" customWidth="1"/>',
      );
    }
    buffer.writeln('</cols>');

    buffer.writeln('<sheetData>');

    var rowIdx = 1;

    // Row 1: Company Title
    final company = companyName?.trim().isNotEmpty == true
        ? companyName!.trim()
        : Branding.companyName;
    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln('    ${_cellStr("A$rowIdx", "$company — ÜRÜN KATALOĞU", style: 2)}');
    buffer.writeln('  </row>');
    rowIdx++;

    // Row 2: Subtitle / Metadata
    final metaText = subtitle ??
        'Dışa Aktarım: ${_dateFormat.format(DateTime.now())} • Toplam: ${products.length} Ürün';
    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln('    ${_cellStr("A$rowIdx", metaText, style: 3)}');
    buffer.writeln('  </row>');
    rowIdx++;

    // Row 3: Blank separator
    rowIdx++;

    // Row 4: Table Headers
    final headerRow = rowIdx;
    buffer.writeln('  <row r="$headerRow">');
    for (var i = 0; i < catalogHeaders.length; i++) {
      final colLetter = _colLetter(i + 1);
      buffer.writeln('    ${_cellStr("$colLetter$headerRow", catalogHeaders[i], style: 4)}');
    }
    buffer.writeln('  </row>');
    rowIdx++;

    // Data Rows
    for (var pIdx = 0; pIdx < products.length; pIdx++) {
      final p = products[pIdx];
      final r = rowIdx;
      final isZebra = pIdx.isOdd;
      final textStyle = isZebra ? 8 : 1;
      final centerStyle = isZebra ? 10 : 7;
      final numStyle = isZebra ? 9 : 5;
      final qtyStyle = isZebra ? 11 : 6;

      buffer.writeln('  <row r="$r">');
      // Col 1: Sıra
      buffer.writeln('    ${_cellNum("A$r", (pIdx + 1).toDouble(), style: centerStyle)}');
      // Col 2: Kategori
      buffer.writeln('    ${_cellStr("B$r", p.category ?? "-", style: textStyle)}');
      // Col 3: Alt Kategori
      buffer.writeln('    ${_cellStr("C$r", p.subCategory ?? "-", style: textStyle)}');
      // Col 4: Cihaz Tipi
      buffer.writeln('    ${_cellStr("D$r", p.deviceType ?? "-", style: textStyle)}');
      // Col 5: Marka
      buffer.writeln('    ${_cellStr("E$r", p.brand ?? "-", style: textStyle)}');
      // Col 6: Ürün Kodu / Model / SKU
      buffer.writeln('    ${_cellStr("F$r", p.sku, style: textStyle)}');
      // Col 7: Barkod
      buffer.writeln('    ${_cellStr("G$r", p.barcode ?? "-", style: centerStyle)}');
      // Col 8: Kullanıcı Dostu Ad
      buffer.writeln('    ${_cellStr("H$r", p.catalogName, style: textStyle)}');
      // Col 9: Teklif Kısa Açıklaması
      buffer.writeln('    ${_cellStr("I$r", p.offerDescription ?? "-", style: textStyle)}');
      // Col 10: Açıklama / Teknik Detay
      buffer.writeln('    ${_cellStr("J$r", p.description ?? "-", style: textStyle)}');
      // Col 11: Tedarikçi
      buffer.writeln('    ${_cellStr("K$r", p.supplier ?? "-", style: textStyle)}');
      // Col 12: Birim
      buffer.writeln('    ${_cellStr("L$r", p.unit, style: centerStyle)}');
      // Col 13: Liste Fiyatı
      final price = p.listPrice ?? 0.0;
      buffer.writeln('    ${_cellNum("M$r", price, style: numStyle)}');
      // Col 14: Para Birimi
      buffer.writeln('    ${_cellStr("N$r", p.priceCurrency, style: centerStyle)}');
      // Col 15: KDV (%)
      buffer.writeln('    ${_cellNum("O$r", p.vatRate, style: centerStyle)}');
      // Col 16: Stok Miktarı
      buffer.writeln('    ${_cellNum("P$r", p.stockQuantity, style: qtyStyle)}');
      // Col 17: Durum
      final statusStr = p.isActive ? "Aktif" : "Pasif";
      buffer.writeln('    ${_cellStr("Q$r", statusStr, style: centerStyle)}');
      // Col 18: Etiketler
      final tagsStr = (p.tags != null && p.tags!.isNotEmpty) ? p.tags!.join(", ") : "-";
      buffer.writeln('    ${_cellStr("R$r", tagsStr, style: textStyle)}');
      // Col 19: Eşleştirme Kodları
      final matchStr = (p.matchCodes != null && p.matchCodes!.isNotEmpty) ? p.matchCodes!.join(", ") : "-";
      buffer.writeln('    ${_cellStr("S$r", matchStr, style: textStyle)}');

      buffer.writeln('  </row>');
      rowIdx++;
    }

    buffer.writeln('</sheetData>');
    buffer.writeln('</worksheet>');
    return buffer.toString();
  }

  static String _generateTemplateSheetXml() {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
    );

    // Column widths for the 13 import template headers:
    // [16, 15, 18, 18, 22, 28, 55, 18, 12, 12, 24, 42, 32]
    final widths = [16.0, 15.0, 18.0, 18.0, 22.0, 28.0, 55.0, 18.0, 12.0, 12.0, 24.0, 42.0, 32.0];
    buffer.writeln('<cols>');
    for (var i = 0; i < widths.length; i++) {
      final colNum = i + 1;
      buffer.writeln(
        '  <col min="$colNum" max="$colNum" width="${widths[i]}" customWidth="1"/>',
      );
    }
    buffer.writeln('</cols>');

    buffer.writeln('<sheetData>');

    // Row 1: Headers
    buffer.writeln('  <row r="1">');
    for (var i = 0; i < templateHeaders.length; i++) {
      final colLetter = _colLetter(i + 1);
      buffer.writeln('    ${_cellStr("${colLetter}1", templateHeaders[i], style: 4)}');
    }
    buffer.writeln('  </row>');

    // Row 2: Sample Row (matches v0.7.9 app.py line 5241)
    buffer.writeln('  <row r="2">');
    buffer.writeln('    ${_cellStr("A2", "Kamera", style: 1)}');
    buffer.writeln('    ${_cellStr("B2", "Hikvision", style: 1)}');
    buffer.writeln('    ${_cellStr("C2", "IP / 4MP", style: 1)}');
    buffer.writeln('    ${_cellStr("D2", "Bullet Kamera", style: 1)}');
    buffer.writeln('    ${_cellStr("E2", "DS-2CDxxxx", style: 1)}');
    buffer.writeln('    ${_cellStr("F2", "4MP IP Bullet Kamera", style: 1)}');
    buffer.writeln('    ${_cellStr("G2", "Katalogdaki ayrıntılı teknik açıklama", style: 1)}');
    buffer.writeln('    ${_cellStr("H2", "Tedarikçi Adı", style: 1)}');
    buffer.writeln('    ${_cellNum("I2", 100.0, style: 5)}');
    buffer.writeln('    ${_cellStr("J2", "USD", style: 7)}');
    buffer.writeln('    ${_cellStr("K2", "IP,PoE,4MP", style: 1)}');
    buffer.writeln('    ${_cellStr("L2", "4 MP, sabit lens, IR gece görüşü, IP67", style: 1)}');
    buffer.writeln('    ${_cellStr("M2", "", style: 1)}');
    buffer.writeln('  </row>');

    // Row 3: Blank
    buffer.writeln('  <row r="3"/>');

    // Row 4: Instructions / Note (matches v0.7.9 app.py line 5242)
    buffer.writeln('  <row r="4">');
    buffer.writeln(
      '    ${_cellStr("A4", "NOT: Resim sütunu opsiyoneldir. Boş bırakılırsa mevcut katalog resmi korunur. Fiyat güncellemesinde resim silinmez.", style: 3)}',
    );
    buffer.writeln('  </row>');

    buffer.writeln('</sheetData>');
    buffer.writeln('</worksheet>');
    return buffer.toString();
  }

  static String _colLetter(int colIndex) {
    var result = '';
    var index = colIndex;
    while (index > 0) {
      final remainder = (index - 1) % 26;
      result = String.fromCharCode(65 + remainder) + result;
      index = (index - 1) ~/ 26;
    }
    return result;
  }

  static String _cellStr(String ref, String text, {int style = 0}) {
    final escaped = _escapeXml(text);
    return '<c r="$ref" t="inlineStr" s="$style"><is><t>$escaped</t></is></c>';
  }

  static String _cellNum(String ref, double val, {int style = 0}) {
    return '<c r="$ref" s="$style"><v>${val.toStringAsFixed(2)}</v></c>';
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  // ── OpenXML Document Architecture Assets ────────────────────────────────────

  static const String _contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
</Types>''';

  static const String _rootRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';

  static const String _workbookXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="Urun_Katalogu" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>''';

  static const String _workbookRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''';

  static const String _stylesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <numFmts count="2">
    <numFmt numFmtId="164" formatCode="#,##0.00"/>
    <numFmt numFmtId="165" formatCode="#,##0"/>
  </numFmts>
  <fonts count="5">
    <font><sz val="10"/><name val="Segoe UI"/></font>
    <font><b/><sz val="10"/><name val="Segoe UI"/></font>
    <font><b/><sz val="14"/><color rgb="FF1E3A8A"/><name val="Segoe UI"/></font>
    <font><i/><sz val="9"/><color rgb="FF64748B"/><name val="Segoe UI"/></font>
    <font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Segoe UI"/></font>
  </fonts>
  <fills count="4">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FF1E3A8A"/></patternFill></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FFF8FAFC"/></patternFill></fill>
  </fills>
  <borders count="2">
    <border><left/><right/><top/><bottom/><diagonal/></border>
    <border>
      <left style="thin"><color rgb="FFE2E8F0"/></left>
      <right style="thin"><color rgb="FFE2E8F0"/></right>
      <top style="thin"><color rgb="FFE2E8F0"/></top>
      <bottom style="thin"><color rgb="FFE2E8F0"/></bottom>
    </border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="12">
    <!-- 0: Default -->
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <!-- 1: Regular Data -->
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>
    <!-- 2: Title (Bold 14pt) -->
    <xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
    <!-- 3: Subtitle / Note (Italic 9pt) -->
    <xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>
    <!-- 4: Table Header (Dark Blue, White Bold) -->
    <xf numFmtId="0" fontId="4" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">
      <alignment horizontal="center" vertical="center" wrapText="1"/>
    </xf>
    <!-- 5: Number 2 decimals -->
    <xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1">
      <alignment horizontal="right"/>
    </xf>
    <!-- 6: Number integer -->
    <xf numFmtId="165" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1">
      <alignment horizontal="right"/>
    </xf>
    <!-- 7: Center text -->
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1">
      <alignment horizontal="center"/>
    </xf>
    <!-- 8: Zebra row text -->
    <xf numFmtId="0" fontId="0" fillId="3" borderId="1" xfId="0" applyFill="1" applyBorder="1"/>
    <!-- 9: Zebra row number 2 decimals -->
    <xf numFmtId="164" fontId="0" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFill="1" applyBorder="1" applyAlignment="1">
      <alignment horizontal="right"/>
    </xf>
    <!-- 10: Zebra center text -->
    <xf numFmtId="0" fontId="0" fillId="3" borderId="1" xfId="0" applyFill="1" applyBorder="1" applyAlignment="1">
      <alignment horizontal="center"/>
    </xf>
    <!-- 11: Zebra number integer -->
    <xf numFmtId="165" fontId="0" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFill="1" applyBorder="1" applyAlignment="1">
      <alignment horizontal="right"/>
    </xf>
  </cellXfs>
</styleSheet>''';
}
