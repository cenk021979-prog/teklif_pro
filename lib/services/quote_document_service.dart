import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/branding.dart';
import '../models/customer.dart';
import '../models/product.dart';
import '../models/quote.dart';
import '../models/user.dart';
import 'pdf/quote_pdf_style.dart';

class QuoteDocumentService {
  static final DateFormat _dateFormat = DateFormat('dd.MM.yyyy', 'tr_TR');
  static final NumberFormat _currency = NumberFormat('#,##0.00', 'tr_TR');
  static Future<pw.ThemeData>? _themeFuture;

  static Future<Uint8List> buildQuotePdf({
    required Quote quote,
    required Customer? customer,
    required User? user,
    QuotePdfStyle style = QuotePdfStyle.kurumsal,
  }) async {
    final document = pw.Document();
    final logoBytes = await rootBundle.load(Branding.logoAsset);
    final logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
    final theme = await _loadTheme();
    final config = style.config;

    final companyName = (user?.companyName?.trim().isNotEmpty ?? false)
        ? user!.companyName!.trim()
        : Branding.companyName;
    final companyContact = user?.fullName ?? 'Firma Yetkilisi';
    final companyPhone = user?.phone ?? '';
    final companyEmail = user?.email ?? '';

    final customerCompany =
        quote.customerCompanyName ?? customer?.companyName ?? '-';
    final customerContact =
        quote.customerContactName ?? customer?.contactName ?? '-';
    final customerPhone = quote.customerPhone ?? customer?.phone ?? '-';
    final customerAddress = quote.customerAddress ?? customer?.address ?? '-';

    final taxOffice = quote.customerTaxOffice ?? customer?.taxOffice;
    final taxNumber = quote.customerTaxNumber ?? customer?.taxNumber;
    final customerEmail = quote.customerEmail ?? customer?.email;

    final taxDetails = <String>[];
    if (taxOffice != null && taxOffice.trim().isNotEmpty) {
      taxDetails.add('VD: ${taxOffice.trim()}');
    }
    if (taxNumber != null && taxNumber.trim().isNotEmpty) {
      taxDetails.add('VN: ${taxNumber.trim()}');
    }
    final taxText = taxDetails.join(' - ');

    document.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          theme: theme,
          margin: pw.EdgeInsets.all(config.pageMargin),
        ),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 8),
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Sayfa ${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(
              fontSize: config.smallFontSize,
              color: PdfColors.grey700,
            ),
          ),
        ),
        build: (context) => [
          pw.Container(
            padding: pw.EdgeInsets.all(config.compactRows ? 12 : 16),
            decoration: pw.BoxDecoration(
              border: config.showCompanyBox
                  ? pw.Border.all(
                      color: config.gridColor,
                      width: config.gridLineWidth,
                    )
                  : pw.Border(
                      bottom: pw.BorderSide(
                        color: config.gridColor,
                        width: 1.0,
                      ),
                    ),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          pw.Container(
                            width: config.compactRows ? 48 : 56,
                            height: config.compactRows ? 48 : 56,
                            decoration: pw.BoxDecoration(
                              borderRadius: pw.BorderRadius.circular(8),
                            ),
                            child: pw.ClipRRect(
                              horizontalRadius: 8,
                              verticalRadius: 8,
                              child: pw.Image(logoImage, fit: pw.BoxFit.cover),
                            ),
                          ),
                          pw.SizedBox(width: 12),
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  companyName,
                                  style: pw.TextStyle(
                                    fontSize: config.compactRows ? 16 : 17,
                                    fontWeight: pw.FontWeight.bold,
                                    color: config.primaryColor,
                                  ),
                                ),
                                pw.SizedBox(height: 3),
                                pw.Text(
                                  companyContact,
                                  style: pw.TextStyle(
                                    fontSize: config.smallFontSize + 1.5,
                                  ),
                                ),
                                if (companyPhone.isNotEmpty)
                                  pw.Text(
                                    'Tel: $companyPhone',
                                    style: pw.TextStyle(
                                      fontSize: config.smallFontSize + 1.5,
                                    ),
                                  ),
                                if (companyEmail.isNotEmpty)
                                  pw.Text(
                                    'E-posta: $companyEmail',
                                    style: pw.TextStyle(
                                      fontSize: config.smallFontSize + 1.5,
                                    ),
                                  ),
                                pw.Text(
                                  'Web: ${Branding.website}',
                                  style: pw.TextStyle(
                                    fontSize: config.smallFontSize + 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 14),
                pw.Expanded(
                  flex: 2,
                  child: pw.Container(
                    padding: pw.EdgeInsets.all(config.compactRows ? 8 : 10),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(
                        color: config.gridColor,
                        width: config.gridLineWidth,
                      ),
                      color: config.showCompanyBox
                          ? null
                          : config.headerBgColor,
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _infoRow(
                          'Tarih',
                          _formatDate(quote.issuedAt ?? quote.createdAt),
                          config,
                        ),
                        _infoRow(
                          'Teklif No',
                          quote.quoteCode ?? '-',
                          config,
                          boldValue: true,
                        ),
                        _infoRow(
                          'TCMB USD/TRY',
                          quote.hasExchangeRate
                              ? _currency.format(quote.exchangeRate!)
                              : '-',
                          config,
                        ),
                        _infoRow(
                          'Kur Tarihi',
                          quote.exchangeRateDate == null
                              ? '-'
                              : _formatDate(quote.exchangeRateDate!),
                          config,
                        ),
                        _infoRow(
                          'Geçerlilik',
                          quote.validUntil == null
                              ? '-'
                              : _formatDate(quote.validUntil!),
                          config,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: config.compactRows ? 10 : 14),
          _sectionTitle('Müşteri Bilgileri', config),
          pw.Table(
            border: pw.TableBorder.all(
              color: config.gridColor,
              width: config.gridLineWidth,
            ),
            columnWidths: {0: const pw.FixedColumnWidth(95)},
            children: [
              _tableTextRow('Firma Adı', customerCompany, config),
              _tableTextRow('Yetkili', customerContact, config),
              _tableTextRow('Telefon', customerPhone, config),
              if (customerEmail != null && customerEmail.trim().isNotEmpty)
                _tableTextRow('E-posta', customerEmail.trim(), config),
              _tableTextRow('Adres', customerAddress, config),
              if (config.showTaxDetails && taxText.isNotEmpty)
                _tableTextRow('Vergi Bilgisi', taxText, config),
            ],
          ),
          pw.SizedBox(height: config.compactRows ? 10 : 14),
          _buildItemsTable(quote.items, config),
          pw.SizedBox(height: config.compactRows ? 10 : 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 3,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _sectionTitle('Açıklamalar ve Koşullar', config),
                    pw.Container(
                      width: double.infinity,
                      padding: pw.EdgeInsets.all(config.compactRows ? 8 : 12),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(
                          color: config.gridColor,
                          width: config.gridLineWidth,
                        ),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _conditionLine(
                            'Kalem fiyatları USD ve KDV hariç girilir. TL karşılıklar TCMB USD/TRY kuru ile hesaplanır.',
                            config,
                          ),
                          _conditionLine(
                            quote.pricesIncludeVat
                                ? 'Fiyatlara KDV dahildir.'
                                : 'Fiyatlara KDV dahil değildir.',
                            config,
                          ),
                          if ((quote.exchangeRateSource ?? '')
                              .trim()
                              .isNotEmpty)
                            _conditionLine(
                              'Uygulanan kur kaynağı: ${quote.exchangeRateSource}.',
                              config,
                            ),
                          if ((quote.deliveryTime ?? '').trim().isNotEmpty)
                            _conditionLine(
                              'Teslimat süresi: ${quote.deliveryTime}.',
                              config,
                            ),
                          if ((quote.paymentTerms ?? '').trim().isNotEmpty)
                            _conditionLine('Ödeme: ${quote.paymentTerms}.', config),
                          if (quote.validUntil != null)
                            _conditionLine(
                              'Teklif geçerlilik süresi: ${_formatDate(quote.validUntil!)}.',
                              config,
                            ),
                          if ((quote.termsAndConditions ?? '')
                              .trim()
                              .isNotEmpty)
                            _conditionLine(quote.termsAndConditions!.trim(), config),
                          if ((quote.notes ?? '').trim().isNotEmpty)
                            _conditionLine(quote.notes!.trim(), config),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 14),
              pw.Expanded(
                flex: 2,
                child: pw.Table(
                  border: pw.TableBorder.all(
                    color: config.gridColor,
                    width: config.gridLineWidth,
                  ),
                  children: [
                    _summaryRow(
                      'Ara Toplam (USD)',
                      quote.subtotalUsd,
                      config,
                      currency: 'USD',
                    ),
                    _summaryRow('Ara Toplam (TL)', quote.subtotal, config),
                    _summaryRow(
                      'Toplam KDV (USD)',
                      quote.vatTotalUsd,
                      config,
                      currency: 'USD',
                    ),
                    _summaryRow('Toplam KDV (TL)', quote.vatTotal, config),
                    _summaryRow(
                      'Genel Toplam (USD)',
                      quote.totalAmountUsd,
                      config,
                      currency: 'USD',
                    ),
                    _summaryRow(
                      'Genel Toplam (TL)',
                      quote.totalAmount,
                      config,
                      highlighted: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (config.showSignatureBlock) ...[
            pw.SizedBox(height: config.compactRows ? 18 : 26),
            pw.Row(
              children: [
                pw.Expanded(child: _signatureBlock('Firma Yetkilisi', config)),
                pw.SizedBox(width: 36),
                pw.Expanded(child: _signatureBlock('Müşteri Onayı', config)),
              ],
            ),
          ],
        ],
      ),
    );

    return document.save();
  }

  static Future<pw.ThemeData> _loadTheme() {
    return _themeFuture ??= () async {
      final baseFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/noto/NotoSans-Regular.ttf'),
      );
      final boldFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/noto/NotoSans-Bold.ttf'),
      );
      return pw.ThemeData.withFont(base: baseFont, bold: boldFont);
    }();
  }

  static pw.Widget _buildItemsTable(
    List<QuoteItem> items,
    QuotePdfThemeConfig config,
  ) {
    final rows = <pw.TableRow>[
      pw.TableRow(
        repeat: true,
        decoration: pw.BoxDecoration(color: config.tableHeaderBg),
        children: [
          _headerCell('No', config),
          _headerCell('Kod', config),
          _headerCell('Ürün / Hizmet Adı', config),
          _headerCell('Miktar', config),
          _headerCell('Birim', config),
          _headerCell('Birim USD', config),
          _headerCell('Birim TL', config),
          _headerCell('KDV', config),
          _headerCell('Toplam TL', config),
        ],
      ),
    ];

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      rows.add(
        pw.TableRow(
          decoration: (i.isOdd && config.alternateRowColor != null)
              ? pw.BoxDecoration(color: config.alternateRowColor!)
              : null,
          children: [
            _cell('${i + 1}', config, align: pw.TextAlign.center),
            _cell(
              formatProductCode(item.productCode, item.description),
              config,
              align: pw.TextAlign.center,
            ),
            _cell(formatDescription(item.description), config),
            _cell(_currency.format(item.quantity), config, align: pw.TextAlign.center),
            _cell(item.unit, config, align: pw.TextAlign.center),
            _cell(
              '${_currency.format(item.unitPriceUsd)} USD',
              config,
              align: pw.TextAlign.right,
            ),
            _cell(
              '${_currency.format(item.unitPrice)} ₺',
              config,
              align: pw.TextAlign.right,
            ),
            _cell(
              '%${item.vatRate.toStringAsFixed(0)}',
              config,
              align: pw.TextAlign.center,
            ),
            _cell(
              '${_currency.format(item.totalPrice)} ₺',
              config,
              align: pw.TextAlign.right,
            ),
          ],
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(
        color: config.gridColor,
        width: config.gridLineWidth,
      ),
      columnWidths: {
        0: const pw.FixedColumnWidth(22),
        1: const pw.FixedColumnWidth(52),
        3: const pw.FixedColumnWidth(44),
        4: const pw.FixedColumnWidth(38),
        5: const pw.FixedColumnWidth(56),
        6: const pw.FixedColumnWidth(50),
        7: const pw.FixedColumnWidth(36),
        8: const pw.FixedColumnWidth(66),
      },
      children: rows,
    );
  }

  static pw.Widget _sectionTitle(String text, QuotePdfThemeConfig config) =>
      pw.Container(
        width: double.infinity,
        padding: pw.EdgeInsets.symmetric(
          horizontal: 8,
          vertical: config.compactRows ? 4 : 5,
        ),
        decoration: pw.BoxDecoration(
          color: config.tableHeaderBg == const PdfColor.fromInt(0xFF1F5EA8)
              ? const PdfColor.fromInt(0xFFECECEC)
              : (config.alternateRowColor ?? const PdfColor.fromInt(0xFFF1F5F9)),
          border: pw.Border(
            left: pw.BorderSide(color: config.primaryColor, width: 3),
          ),
        ),
        child: pw.Text(
          text,
          style: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: config.headerFontSize,
            color: PdfColors.grey900,
          ),
        ),
      );

  static pw.TableRow _tableTextRow(
    String label,
    String value,
    QuotePdfThemeConfig config,
  ) =>
      pw.TableRow(
        children: [
          _cell(label, config, bold: true),
          _cell(value, config),
        ],
      );

  static pw.TableRow _summaryRow(
    String label,
    double value,
    QuotePdfThemeConfig config, {
    bool highlighted = false,
    String currency = 'TRY',
  }) =>
      pw.TableRow(
        decoration: highlighted
            ? pw.BoxDecoration(color: config.primaryColor)
            : null,
        children: [
          _cell(
            label,
            config,
            bold: true,
            textColor: highlighted ? PdfColors.white : PdfColors.black,
          ),
          _cell(
            '${_currency.format(value)} ${currency == 'USD' ? 'USD' : '₺'}',
            config,
            align: pw.TextAlign.right,
            bold: true,
            textColor: highlighted ? PdfColors.white : PdfColors.black,
          ),
        ],
      );

  static pw.Widget _signatureBlock(
    String title,
    QuotePdfThemeConfig config,
  ) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: config.headerFontSize,
            ),
          ),
          pw.SizedBox(height: config.compactRows ? 20 : 26),
          pw.Container(
            height: 1,
            decoration: pw.BoxDecoration(color: config.gridColor),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            'İmza / Kaşe',
            style: pw.TextStyle(
              fontSize: config.smallFontSize,
              color: PdfColors.grey700,
            ),
          ),
        ],
      );

  static pw.Widget _conditionLine(
    String value,
    QuotePdfThemeConfig config,
  ) =>
      pw.Padding(
        padding: pw.EdgeInsets.only(bottom: config.compactRows ? 4 : 5),
        child: pw.Text(
          value,
          style: pw.TextStyle(fontSize: config.bodyFontSize),
        ),
      );

  static pw.Widget _infoRow(
    String label,
    String value,
    QuotePdfThemeConfig config, {
    bool boldValue = false,
  }) =>
      pw.Padding(
        padding: pw.EdgeInsets.only(bottom: config.compactRows ? 3 : 5),
        child: pw.Row(
          children: [
            pw.SizedBox(
              width: 54,
              child: pw.Text(
                '$label:',
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: config.bodyFontSize,
                ),
              ),
            ),
            pw.Expanded(
              child: pw.Text(
                value,
                style: pw.TextStyle(
                  fontSize: config.bodyFontSize,
                  fontWeight:
                      boldValue ? pw.FontWeight.bold : pw.FontWeight.normal,
                ),
              ),
            ),
          ],
        ),
      );

  static pw.Widget _headerCell(
    String text,
    QuotePdfThemeConfig config,
  ) =>
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(
          horizontal: 4,
          vertical: config.cellPadding + 1.5,
        ),
        child: pw.Text(
          text,
          style: pw.TextStyle(
            color: config.tableHeaderTextColor,
            fontSize: config.headerFontSize,
            fontWeight: pw.FontWeight.bold,
          ),
          textAlign: pw.TextAlign.center,
        ),
      );

  static pw.Widget _cell(
    String text,
    QuotePdfThemeConfig config, {
    pw.TextAlign align = pw.TextAlign.left,
    bool bold = false,
    PdfColor textColor = PdfColors.black,
  }) =>
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(
          horizontal: 4,
          vertical: config.cellPadding,
        ),
        child: pw.Text(
          text,
          textAlign: align,
          style: pw.TextStyle(
            fontSize: config.bodyFontSize,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: textColor,
          ),
        ),
      );

  static String _formatDate(DateTime value) => _dateFormat.format(value);

  static String formatProductCode(String? code, [String? description]) {
    if (code == null || code.trim().isEmpty) return '-';
    final dummy = Product(
      id: 0,
      name: (description ?? '').split('\n').firstOrNull ?? '',
      displayName: (description ?? '').split('\n').firstOrNull,
      productType: 'inventory',
      sku: code,
      unit: 'Adet',
      servicePriceUsd: 0,
      sitePriceUsd: 0,
      priceCurrency: 'USD',
      vatRate: 20,
      trackInventory: false,
      stockQuantity: 0,
      reorderLevel: 0,
      isActive: true,
      createdAt: DateTime(2026),
    );
    final pres = dummy.presentationCode.trim();
    if (pres.isEmpty || pres.contains('|') || pres.startsWith('v07')) {
      return '-';
    }
    return pres;
  }

  static String _normalizeForDedup(String text) {
    return text
        .replaceAll('İ', 'i')
        .replaceAll('I', 'i')
        .toLowerCase()
        .replaceAll('ı', 'i')
        .replaceAll('ş', 's')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[\s\.,:;\-_/\\()\[\]]+'), ' ')
        .trim();
  }

  static String formatDescription(String description) {
    final lines = description
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '-';
    if (lines.length == 1) return lines.first;

    final deduped = <String>[];
    for (final line in lines) {
      final norm = _normalizeForDedup(line);
      if (norm.isEmpty) continue;
      final alreadyExists =
          deduped.any((existing) => _normalizeForDedup(existing) == norm);
      if (!alreadyExists) {
        deduped.add(line);
      }
    }
    return deduped.isEmpty ? '-' : deduped.join('\n');
  }
}
