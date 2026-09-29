// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';

import '../core/branding.dart';
import '../models/customer.dart';
import '../models/quote.dart';
import '../models/user.dart';
import 'quote_document_service.dart';

class QuoteExcelService {
  static final DateFormat _dateFormat = DateFormat('dd.MM.yyyy', 'tr_TR');

  static String safeFileName(Quote quote, Customer? customer) {
    final code = quote.quoteCode?.trim().isNotEmpty == true
        ? quote.quoteCode!.trim()
        : 'TEKLIF_${quote.id}';
    final rawCustomer =
        preferSnapshotText(quote.customerCompanyName, customer?.companyName) ??
        'Musteri';
    final cleanCustomer = rawCustomer
        .replaceAll(RegExp(r'[^\w\d\-_\s]', unicode: true), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    return '${code}_${cleanCustomer}_Teklif.xlsx';
  }

  static Uint8List buildQuoteXlsx({
    required Quote quote,
    required Customer? customer,
    required User? user,
  }) {
    final sheetXml = _generateWorksheetXml(
      quote: quote,
      customer: customer,
      user: user,
    );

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

  static String _generateWorksheetXml({
    required Quote quote,
    required Customer? customer,
    required User? user,
  }) {
    final withVat = quote.vatIncluded;
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
    );

    // Column widths: A:8, B:16, C:45, D:10, E:10, F:14, G:12, H:14, I:12, J:16
    buffer.writeln('<cols>');
    buffer.writeln('  <col min="1" max="1" width="8.0" customWidth="1"/>');
    buffer.writeln('  <col min="2" max="2" width="16.0" customWidth="1"/>');
    buffer.writeln('  <col min="3" max="3" width="45.0" customWidth="1"/>');
    buffer.writeln('  <col min="4" max="4" width="10.0" customWidth="1"/>');
    buffer.writeln('  <col min="5" max="5" width="10.0" customWidth="1"/>');
    buffer.writeln('  <col min="6" max="6" width="14.0" customWidth="1"/>');
    buffer.writeln('  <col min="7" max="7" width="12.0" customWidth="1"/>');
    buffer.writeln('  <col min="8" max="8" width="14.0" customWidth="1"/>');
    buffer.writeln('  <col min="9" max="9" width="12.0" customWidth="1"/>');
    buffer.writeln('  <col min="10" max="10" width="16.0" customWidth="1"/>');
    buffer.writeln('</cols>');

    buffer.writeln('<sheetData>');

    var rowIdx = 1;

    // Row 1: Company Name
    final companyName = (user?.companyName?.trim().isNotEmpty ?? false)
        ? user!.companyName!.trim()
        : Branding.companyName;
    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln('    ${_cellStr("A$rowIdx", companyName, style: 2)}');
    buffer.writeln('  </row>');
    rowIdx++;

    // Row 2: Document Title
    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln('    ${_cellStr("A$rowIdx", "FİYAT TEKLİFİ", style: 1)}');
    buffer.writeln('  </row>');
    rowIdx++;

    // Row 3: Customer & Quote Header Row 1
    final customerCompany =
        preferSnapshotText(quote.customerCompanyName, customer?.companyName) ??
        '-';
    final customerContact =
        preferSnapshotText(quote.customerContactName, customer?.contactName) ??
        '-';
    final quoteCode = quote.quoteCode ?? '-';

    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln('    ${_cellStr("A$rowIdx", "Firma / Müşteri:", style: 1)}');
    buffer.writeln('    ${_cellStr("B$rowIdx", customerCompany, style: 0)}');
    buffer.writeln('    ${_cellStr("E$rowIdx", "İlgili Kişi:", style: 1)}');
    buffer.writeln('    ${_cellStr("F$rowIdx", customerContact, style: 0)}');
    buffer.writeln('    ${_cellStr("I$rowIdx", "Teklif No:", style: 1)}');
    buffer.writeln('    ${_cellStr("J$rowIdx", quoteCode, style: 1)}');
    buffer.writeln('  </row>');
    rowIdx++;

    // Row 4: Phone, Email, Date
    final customerPhone =
        preferSnapshotText(quote.customerPhone, customer?.phone) ?? '-';
    final customerEmail =
        preferSnapshotText(quote.customerEmail, customer?.email) ?? '-';
    final quoteDate = _formatDate(quote.issuedAt ?? quote.createdAt);

    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln('    ${_cellStr("A$rowIdx", "Telefon:", style: 1)}');
    buffer.writeln('    ${_cellStr("B$rowIdx", customerPhone, style: 0)}');
    buffer.writeln('    ${_cellStr("E$rowIdx", "E-posta:", style: 1)}');
    buffer.writeln('    ${_cellStr("F$rowIdx", customerEmail, style: 0)}');
    buffer.writeln('    ${_cellStr("I$rowIdx", "Tarih:", style: 1)}');
    buffer.writeln('    ${_cellStr("J$rowIdx", quoteDate, style: 0)}');
    buffer.writeln('  </row>');
    rowIdx++;

    // Row 5: Address, FX rates
    final customerAddress =
        preferSnapshotText(quote.customerAddress, customer?.address) ?? '-';
    final usdRate = quote.hasExchangeRate
        ? quote.exchangeRate!.toStringAsFixed(2)
        : '-';
    final eurRate = quote.eurExchangeRate != null
        ? quote.eurExchangeRate!.toStringAsFixed(2)
        : '-';

    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln('    ${_cellStr("A$rowIdx", "Adres:", style: 1)}');
    buffer.writeln('    ${_cellStr("B$rowIdx", customerAddress, style: 0)}');
    buffer.writeln('    ${_cellStr("E$rowIdx", "USD/TRY:", style: 1)}');
    buffer.writeln('    ${_cellStr("F$rowIdx", usdRate, style: 0)}');
    buffer.writeln('    ${_cellStr("I$rowIdx", "EUR/TRY:", style: 1)}');
    buffer.writeln('    ${_cellStr("J$rowIdx", eurRate, style: 0)}');
    buffer.writeln('  </row>');
    rowIdx++;

    // Row 6: Empty spacer
    rowIdx++;

    // Row 7: Items Table Header
    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln('    ${_cellStr("A$rowIdx", "Sıra No", style: 3)}');
    buffer.writeln('    ${_cellStr("B$rowIdx", "Ürün Kodu", style: 3)}');
    buffer.writeln(
      '    ${_cellStr("C$rowIdx", "Ürün / Hizmet Açıklaması", style: 3)}',
    );
    buffer.writeln('    ${_cellStr("D$rowIdx", "Miktar", style: 3)}');
    buffer.writeln('    ${_cellStr("E$rowIdx", "Birim", style: 3)}');
    buffer.writeln('    ${_cellStr("F$rowIdx", "Liste Fiyatı", style: 3)}');
    buffer.writeln('    ${_cellStr("G$rowIdx", "İskonto (%)", style: 3)}');
    buffer.writeln('    ${_cellStr("H$rowIdx", "Birim Fiyat", style: 3)}');
    buffer.writeln('    ${_cellStr("I$rowIdx", "Para Birimi", style: 3)}');
    buffer.writeln('    ${_cellStr("J$rowIdx", "Toplam Tutar", style: 3)}');
    buffer.writeln('  </row>');
    rowIdx++;

    // Item rows
    for (var i = 0; i < quote.items.length; i++) {
      final item = quote.items[i];
      buffer.writeln('  <row r="$rowIdx">');
      buffer.writeln('    ${_cellNum("A$rowIdx", i + 1, style: 5)}');
      buffer.writeln(
        '    ${_cellStr("B$rowIdx", item.productCode ?? '', style: 4)}',
      );
      buffer.writeln('    ${_cellStr("C$rowIdx", item.description, style: 4)}');
      buffer.writeln('    ${_cellNum("D$rowIdx", item.quantity, style: 5)}');
      buffer.writeln('    ${_cellStr("E$rowIdx", item.unit, style: 4)}');
      buffer.writeln(
        '    ${_cellNum("F$rowIdx", item.nativeListPrice, style: 6)}',
      );
      buffer.writeln(
        '    ${_cellNum("G$rowIdx", item.discountRate, style: 5)}',
      );
      buffer.writeln(
        '    ${_cellNum("H$rowIdx", item.nativeUnitPrice, style: 6)}',
      );
      buffer.writeln(
        '    ${_cellStr("I$rowIdx", item.priceCurrency, style: 4)}',
      );
      buffer.writeln(
        '    ${_cellNum("J$rowIdx", item.nativeLineTotal(withVat: withVat), style: 6)}',
      );
      buffer.writeln('  </row>');
      rowIdx++;
    }

    // Spacer row
    rowIdx++;

    // Currency totals breakdown (KDV anahtarına göre net veya brüt)
    final nativeTotals = quote.nativeTotalsFor(withVat: withVat);
    for (final entry in nativeTotals.entries) {
      final cur = entry.key;
      final total = entry.value;

      buffer.writeln('  <row r="$rowIdx">');
      buffer.writeln(
        '    ${_cellStr("I$rowIdx", withVat ? "$cur Kalemleri (KDV Dahil):" : "$cur Kalemleri (KDV Hariç):", style: 8)}',
      );
      buffer.writeln('    ${_cellNum("J$rowIdx", total, style: 9)}');
      buffer.writeln('  </row>');
      rowIdx++;
    }

    // TL Grand Total
    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln(
      '    ${_cellStr("I$rowIdx", "Genel Toplam (TL):", style: 8)}',
    );
    buffer.writeln(
      '    ${_cellNum("J$rowIdx", quote.customerTotal, style: 9)}',
    );
    buffer.writeln('  </row>');
    rowIdx++;

    // USD Grand Total Equivalent
    if (quote.hasForeignCurrency || quote.customerTotalUsd > 0) {
      buffer.writeln('  <row r="$rowIdx">');
      buffer.writeln(
        '    ${_cellStr("I$rowIdx", "Genel Toplam (USD):", style: 8)}',
      );
      buffer.writeln(
        '    ${_cellNum("J$rowIdx", quote.customerTotalUsd, style: 9)}',
      );
      buffer.writeln('  </row>');
      rowIdx++;
    }

    // Spacer row
    rowIdx++;

    // Terms & Conditions section
    buffer.writeln('  <row r="$rowIdx">');
    buffer.writeln(
      '    ${_cellStr("A$rowIdx", "Teklif Koşulları ve Notlar", style: 1)}',
    );
    buffer.writeln('  </row>');
    rowIdx++;

    final conditions = <String>[];
    conditions.add(
      withVat
          ? QuoteDocumentService.vatIncludedText
          : QuoteDocumentService.vatExcludedText,
    );
    if ((quote.deliveryTime ?? '').trim().isNotEmpty) {
      conditions.add('Teslimat Süresi: ${quote.deliveryTime!.trim()}');
    }
    if ((quote.paymentTerms ?? '').trim().isNotEmpty) {
      conditions.add('Ödeme Koşulları: ${quote.paymentTerms!.trim()}');
    }
    if (quote.validUntil != null) {
      conditions.add('Geçerlilik: ${_formatDate(quote.validUntil!)}');
    }
    if ((quote.exchangeRateSource ?? '').trim().isNotEmpty) {
      conditions.add('Kur Kaynağı: ${quote.exchangeRateSource!.trim()}');
    }
    if ((quote.termsAndConditions ?? '').trim().isNotEmpty) {
      conditions.add(quote.termsAndConditions!.trim());
    }
    if ((quote.notes ?? '').trim().isNotEmpty) {
      conditions.add(quote.notes!.trim());
    }

    for (final cond in conditions) {
      buffer.writeln('  <row r="$rowIdx">');
      buffer.writeln('    ${_cellStr("A$rowIdx", cond, style: 0)}');
      buffer.writeln('  </row>');
      rowIdx++;
    }

    buffer.writeln('</sheetData>');
    buffer.writeln('</worksheet>');
    return buffer.toString();
  }

  static String _cellStr(String ref, String val, {int style = 0}) {
    final escaped = _escapeXml(val);
    final s = style > 0 ? ' s="$style"' : '';
    return '<c r="$ref"$s t="inlineStr"><is><t>$escaped</t></is></c>';
  }

  static String _cellNum(String ref, num val, {int style = 0}) {
    final s = style > 0 ? ' s="$style"' : '';
    return '<c r="$ref"$s t="n"><v>$val</v></c>';
  }

  static String _escapeXml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _formatDate(DateTime date) {
    try {
      return _dateFormat.format(date);
    } catch (_) {
      return '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
    }
  }

  static const String _contentTypesXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\n'
      '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\n'
      '  <Default Extension="xml" ContentType="application/xml"/>\n'
      '  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>\n'
      '  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>\n'
      '  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>\n'
      '</Types>';

  static const String _rootRelsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
      '  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>\n'
      '</Relationships>';

  static const String _workbookXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">\n'
      '  <sheets>\n'
      '    <sheet name="Teklif" sheetId="1" r:id="rId1"/>\n'
      '  </sheets>\n'
      '</workbook>';

  static const String _workbookRelsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
      '  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>\n'
      '  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>\n'
      '</Relationships>';

  static const String _stylesXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">\n'
      '  <numFmts count="1">\n'
      '    <numFmt numFmtId="164" formatCode="#,##0.00"/>\n'
      '  </numFmts>\n'
      '  <fonts count="4">\n'
      '    <font><sz val="11"/><name val="Calibri"/></font>\n'
      '    <font><b/><sz val="11"/><name val="Calibri"/></font>\n'
      '    <font><b/><sz val="14"/><name val="Calibri"/></font>\n'
      '    <font><sz val="10"/><color rgb="FF666666"/><name val="Calibri"/></font>\n'
      '  </fonts>\n'
      '  <fills count="4">\n'
      '    <fill><patternFill patternType="none"/></fill>\n'
      '    <fill><patternFill patternType="gray125"/></fill>\n'
      '    <fill><patternFill patternType="solid"><fgColor rgb="FFF2F2F7"/></patternFill></fill>\n'
      '    <fill><patternFill patternType="solid"><fgColor rgb="FFF9F9FB"/></patternFill></fill>\n'
      '  </fills>\n'
      '  <borders count="2">\n'
      '    <border/>\n'
      '    <border>\n'
      '      <left style="thin"><color rgb="FFD2D2D7"/></left>\n'
      '      <right style="thin"><color rgb="FFD2D2D7"/></right>\n'
      '      <top style="thin"><color rgb="FFD2D2D7"/></top>\n'
      '      <bottom style="thin"><color rgb="FFD2D2D7"/></bottom>\n'
      '    </border>\n'
      '  </borders>\n'
      '  <cellStyleXfs count="1">\n'
      '    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>\n'
      '  </cellStyleXfs>\n'
      '  <cellXfs count="10">\n'
      '    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>\n'
      '    <xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>\n'
      '    <xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>\n'
      '    <xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>\n'
      '    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>\n'
      '    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"><alignment horizontal="right"/></xf>\n'
      '    <xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"><alignment horizontal="right"/></xf>\n'
      '    <xf numFmtId="164" fontId="1" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"><alignment horizontal="right"/></xf>\n'
      '    <xf numFmtId="0" fontId="1" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>\n'
      '    <xf numFmtId="164" fontId="1" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"><alignment horizontal="right"/></xf>\n'
      '  </cellXfs>\n'
      '  <cellStyles count="1">\n'
      '    <cellStyle name="Normal" xfId="0" builtinId="0"/>\n'
      '  </cellStyles>\n'
      '</styleSheet>';
}
