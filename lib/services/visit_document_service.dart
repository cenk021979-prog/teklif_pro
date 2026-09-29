import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/branding.dart';
import '../models/customer.dart';
import '../models/user.dart';
import '../models/visit.dart';

class VisitDocumentService {
  static final DateFormat _dateTimeFormat = DateFormat(
    'dd.MM.yyyy HH:mm',
    'tr_TR',
  );
  static Future<pw.ThemeData>? _themeFuture;

  static List<String> itemTableHeaders() => const [
    'No',
    'Kod',
    'Malzeme / Hizmet',
    'Miktar',
    'Birim TL',
    'Toplam TL',
  ];

  static List<(String, String)> headerInfoRows(ServiceVisit visit) => [
    ('Form Tarihi', _formatDateTime(visit.scheduledDate)),
    ('Servis No', visit.serviceCode ?? '-'),
    ('Durum', visit.statusLabel.isEmpty ? '-' : visit.statusLabel),
    (
      'Ücret Durumu',
      visit.chargeTypeLabel.isEmpty ? '-' : visit.chargeTypeLabel,
    ),
  ];

  static List<String> conditionLines(ServiceVisit visit) => [
    'Servis ve malzeme bedelleri Türk Lirası (TL) cinsindendir.',
    if ((visit.notes ?? '').trim().isNotEmpty) visit.notes!.trim(),
    if ((visit.technicianNotes ?? '').trim().isNotEmpty)
      'Teknisyen notu: ${visit.technicianNotes!.trim()}',
  ];

  static List<(String, String)> summaryRows(ServiceVisit visit) {
    final pricing = visit.customerPricing;
    return [
      ('Malzeme (TL)', pricing.formattedMaterialTotalTl),
      ('İşçilik (TL)', pricing.formattedLaborAmountTl),
      ('KDV (TL)', pricing.formattedVatTotalTl),
      ('Genel Toplam (TL)', pricing.formattedGrandTotalTl),
    ];
  }

  static List<String> collectDocumentVisibleStrings({
    required ServiceVisit visit,
    required Customer? customer,
    required User? user,
  }) {
    final pricing = visit.customerPricing;
    final companyName = (user?.companyName?.trim().isNotEmpty ?? false)
        ? user!.companyName!.trim()
        : Branding.companyName;
    final companyContact = user?.fullName ?? 'Firma Yetkilisi';
    final companyPhone = user?.phone ?? Branding.companyPhoneDisplay;
    final companyEmail = user?.email ?? '';

    final customerCompany =
        visit.customerCompanyName ?? customer?.companyName ?? '-';
    final customerContact =
        visit.customerContactName ?? customer?.contactName ?? '-';
    final customerPhone = visit.customerPhone ?? customer?.phone ?? '-';
    final customerAddress = visit.customerAddress ?? customer?.address ?? '-';

    return [
      companyName,
      companyContact,
      if (companyPhone.isNotEmpty) 'Tel: $companyPhone',
      if (companyEmail.isNotEmpty) 'E-posta: $companyEmail',
      for (final row in headerInfoRows(visit)) ...['${row.$1}:', row.$2],
      'Firma Bilgileri',
      'Firma Adı',
      customerCompany,
      'Yetkili',
      customerContact,
      'Telefon',
      customerPhone,
      'Adres',
      customerAddress,
      'Servis Bilgileri',
      'Teknisyen',
      (visit.technicianName ?? '').trim().isEmpty
          ? '-'
          : visit.technicianName!.trim(),
      'Gerçekleşen',
      visit.actualDate == null ? '-' : _formatDateTime(visit.actualDate!),
      'Şikayet / Talep',
      (visit.complaint ?? '').trim().isEmpty ? '-' : visit.complaint!.trim(),
      ...itemTableHeaders(),
      if (pricing.items.isEmpty)
        'Malzeme kalemi bulunmuyor'
      else
        for (var i = 0; i < pricing.items.length; i++) ...[
          '${i + 1}',
          pricing.items[i].productCode ?? '-',
          pricing.items[i].materialName,
          pricing.items[i].formattedQuantity,
          pricing.items[i].formattedUnitPriceTl,
          pricing.items[i].formattedTotalPriceTl,
        ],
      'Açıklamalar ve Notlar',
      ...conditionLines(visit),
      for (final row in summaryRows(visit)) ...[row.$1, row.$2],
      'Servis Personeli',
      'Müşteri Onayı',
      'İmza / Kaşe',
    ];
  }

  static Future<Uint8List> buildVisitPdf({
    required ServiceVisit visit,
    required Customer? customer,
    required User? user,
  }) async {
    final document = pw.Document();
    final logoBytes = await rootBundle.load(Branding.logoAsset);
    final logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
    final theme = await _loadTheme();
    final pricing = visit.customerPricing;

    final companyName = (user?.companyName?.trim().isNotEmpty ?? false)
        ? user!.companyName!.trim()
        : Branding.companyName;
    final companyContact = user?.fullName ?? 'Firma Yetkilisi';
    final companyPhone = user?.phone ?? Branding.companyPhoneDisplay;
    final companyEmail = user?.email ?? '';

    final customerCompany =
        visit.customerCompanyName ?? customer?.companyName ?? '-';
    final customerContact =
        visit.customerContactName ?? customer?.contactName ?? '-';
    final customerPhone = visit.customerPhone ?? customer?.phone ?? '-';
    final customerAddress = visit.customerAddress ?? customer?.address ?? '-';

    document.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          theme: theme,
          margin: const pw.EdgeInsets.all(28),
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(18),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey600),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Container(
                        width: 58,
                        height: 58,
                        decoration: pw.BoxDecoration(
                          borderRadius: pw.BorderRadius.circular(10),
                        ),
                        child: pw.ClipRRect(
                          horizontalRadius: 10,
                          verticalRadius: 10,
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
                                fontSize: 18,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 4),
                            pw.Text(
                              companyContact,
                              style: const pw.TextStyle(fontSize: 10),
                            ),
                            if (companyPhone.isNotEmpty)
                              pw.Text(
                                'Tel: $companyPhone',
                                style: const pw.TextStyle(fontSize: 10),
                              ),
                            if (companyEmail.isNotEmpty)
                              pw.Text(
                                'E-posta: $companyEmail',
                                style: const pw.TextStyle(fontSize: 10),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 16),
                pw.Expanded(
                  flex: 2,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey500),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        for (final row in headerInfoRows(visit))
                          _infoRow(row.$1, row.$2),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          _sectionTitle('Firma Bilgileri'),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey600),
            columnWidths: {0: const pw.FixedColumnWidth(100)},
            children: [
              _tableTextRow('Firma Adı', customerCompany),
              _tableTextRow('Yetkili', customerContact),
              _tableTextRow('Telefon', customerPhone),
              _tableTextRow('Adres', customerAddress),
            ],
          ),
          pw.SizedBox(height: 14),
          _sectionTitle('Servis Bilgileri'),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey600),
            columnWidths: {0: const pw.FixedColumnWidth(100)},
            children: [
              _tableTextRow(
                'Teknisyen',
                (visit.technicianName ?? '').trim().isEmpty
                    ? '-'
                    : visit.technicianName!.trim(),
              ),
              _tableTextRow(
                'Gerçekleşen',
                visit.actualDate == null
                    ? '-'
                    : _formatDateTime(visit.actualDate!),
              ),
              _tableTextRow(
                'Şikayet / Talep',
                (visit.complaint ?? '').trim().isEmpty
                    ? '-'
                    : visit.complaint!.trim(),
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          _buildItemsTable(pricing.items),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 3,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _sectionTitle('Açıklamalar ve Notlar'),
                    pw.Container(
                      width: double.infinity,
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey600),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          for (final line in conditionLines(visit))
                            _conditionLine(line),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                flex: 2,
                child: pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.grey600),
                  children: [
                    _summaryRow(
                      'Malzeme (TL)',
                      pricing.formattedMaterialTotalTl,
                    ),
                    _summaryRow(
                      'İşçilik (TL)',
                      pricing.formattedLaborAmountTl,
                    ),
                    _summaryRow('KDV (TL)', pricing.formattedVatTotalTl),
                    _summaryRow(
                      'Genel Toplam (TL)',
                      pricing.formattedGrandTotalTl,
                      highlighted: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 30),
          pw.Row(
            children: [
              pw.Expanded(child: _signatureBlock('Servis Personeli')),
              pw.SizedBox(width: 36),
              pw.Expanded(child: _signatureBlock('Müşteri Onayı')),
            ],
          ),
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
    List<ServiceVisitCustomerItemPricing> items,
  ) {
    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(color: const PdfColor.fromInt(0xFF1F5EA8)),
        children: [
          for (final header in itemTableHeaders()) _headerCell(header),
        ],
      ),
    ];

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      rows.add(
        pw.TableRow(
          children: [
            _cell('${i + 1}', align: pw.TextAlign.center),
            _cell(item.productCode ?? '-', align: pw.TextAlign.center),
            _cell(item.materialName),
            _cell(item.formattedQuantity, align: pw.TextAlign.center),
            _cell(item.formattedUnitPriceTl, align: pw.TextAlign.right),
            _cell(item.formattedTotalPriceTl, align: pw.TextAlign.right),
          ],
        ),
      );
    }

    if (items.isEmpty) {
      rows.add(
        pw.TableRow(
          children: [
            _cell('-', align: pw.TextAlign.center),
            _cell('-', align: pw.TextAlign.center),
            _cell('Malzeme kalemi bulunmuyor'),
            _cell('-', align: pw.TextAlign.center),
            _cell('-', align: pw.TextAlign.right),
            _cell('-', align: pw.TextAlign.right),
          ],
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey600),
      columnWidths: {
        0: const pw.FixedColumnWidth(28),
        1: const pw.FixedColumnWidth(64),
        3: const pw.FixedColumnWidth(54),
        4: const pw.FixedColumnWidth(76),
        5: const pw.FixedColumnWidth(80),
      },
      children: rows,
    );
  }

  static pw.Widget _sectionTitle(String text) => pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: pw.BoxDecoration(color: const PdfColor.fromInt(0xFFECECEC)),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
    ),
  );

  static pw.TableRow _tableTextRow(String label, String value) =>
      pw.TableRow(children: [_cell(label, bold: true), _cell(value)]);

  static pw.TableRow _summaryRow(
    String label,
    String formattedValue, {
    bool highlighted = false,
  }) => pw.TableRow(
    decoration: highlighted
        ? pw.BoxDecoration(color: const PdfColor.fromInt(0xFF1F5EA8))
        : null,
    children: [
      _cell(
        label,
        bold: true,
        textColor: highlighted ? PdfColors.white : PdfColors.black,
      ),
      _cell(
        formattedValue,
        align: pw.TextAlign.right,
        bold: true,
        textColor: highlighted ? PdfColors.white : PdfColors.black,
      ),
    ],
  );

  static pw.Widget _signatureBlock(String title) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      pw.Text(
        title,
        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
      ),
      pw.SizedBox(height: 26),
      pw.Container(
        height: 1,
        decoration: const pw.BoxDecoration(color: PdfColors.grey600),
      ),
      pw.SizedBox(height: 4),
      pw.Text('İmza / Kaşe', style: const pw.TextStyle(fontSize: 9)),
    ],
  );

  static pw.Widget _conditionLine(String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
  );

  static pw.Widget _infoRow(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Row(
      children: [
        pw.SizedBox(
          width: 72,
          child: pw.Text(
            '$label:',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
          ),
        ),
        pw.Expanded(
          child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
        ),
      ],
    ),
  );

  static pw.Widget _headerCell(String text) => pw.Padding(
    padding: const pw.EdgeInsets.all(6),
    child: pw.Text(
      text,
      style: pw.TextStyle(
        color: PdfColors.white,
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
      ),
      textAlign: pw.TextAlign.center,
    ),
  );

  static pw.Widget _cell(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    bool bold = false,
    PdfColor textColor = PdfColors.black,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.all(6),
    child: pw.Text(
      text,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: 9,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: textColor,
      ),
    ),
  );

  static String _formatDateTime(DateTime value) =>
      _dateTimeFormat.format(value);
}
