import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/branding.dart';
import '../models/customer.dart';
import '../models/user.dart';
import '../models/visit.dart';
import 'visit_output_photos.dart';

class VisitDocumentService {
  static final DateFormat _dateTimeFormat = DateFormat(
    'dd.MM.yyyy HH:mm',
    'tr_TR',
  );
  static Future<pw.ThemeData>? _themeFuture;

  /// TP-019D: müşteri belgesinde kod, birim ve satır tutarı yoktur.
  static List<String> itemTableHeaders() => const [
    'No',
    'Malzeme / Hizmet',
    'Miktar',
  ];

  static const totalLabel = 'Toplam Servis Bedeli';

  /// TP-PDF-LAYOUT-001: bu eşiğin üstündeki notlar tablo hücresi yerine
  /// sayfalar arasında akan metin olarak basılır (hücre bölünemez).
  static const _longTextChars = 240;
  static const _longTextLines = 4;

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
    // TP-021: ücretsiz v2 serviste işçilik alınmaz, malzeme bedeli yansır.
    if (visit.isV2 && visit.chargeType != 'paid')
      'Servis işçiliği ücretsizdir; kullanılan malzeme bedeli yansıtılmıştır.',
    if (!visit.isChargeable)
      '${visit.chargeTypeLabel} kapsamında ücretlendirilmez.'
    else if (visit.vatRate > 0)
      'Servis bedeli Türk Lirası (TL) cinsindendir, KDV dahildir.'
    else
      'Servis bedeli Türk Lirası (TL) cinsindendir.',
    if ((visit.notes ?? '').trim().isNotEmpty) visit.notes!.trim(),
  ];

  /// Müşteriye giden tek tutar: final servis bedeli. Ara toplam, KDV,
  /// yuvarlama ve kalem tutarları iç hesaptır; belgeye çıkmaz.
  static List<(String, String)> summaryRows(ServiceVisit visit) => [
    (totalLabel, visit.formattedPayableTotalTl),
  ];

  static String _orDash(String? value) =>
      (value ?? '').trim().isEmpty ? '-' : value!.trim();

  static bool _isLongText(String value) =>
      value.length > _longTextChars ||
      '\n'.allMatches(value).length >= _longTextLines - 1;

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
    final resultLabel = visit.serviceResultLabel?.trim();
    final resultNote = (visit.resultNote ?? '').trim();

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
      _orDash(visit.complaint),
      'Yapılan İşlem',
      _orDash(visit.technicianNotes),
      if (resultLabel != null && resultLabel.isNotEmpty) ...[
        'Servis Sonucu',
        resultLabel,
      ],
      if (resultNote.isNotEmpty) ...[
        'Sonu\u00e7 A\u00e7\u0131klamas\u0131',
        resultNote,
      ],
      ...itemTableHeaders(),
      if (pricing.items.isEmpty)
        'Malzeme kalemi bulunmuyor'
      else
        for (var i = 0; i < pricing.items.length; i++) ...[
          '${i + 1}',
          pricing.items[i].materialName,
          pricing.items[i].formattedQuantity,
        ],
      'Notlar',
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
    List<VisitOutputPhoto> photos = const [],
  }) async {
    final document = pw.Document();
    final logoBytes = await rootBundle.load(Branding.logoWideAsset);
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

    final complaint = _orDash(visit.complaint);
    final technicianNotes = _orDash(visit.technicianNotes);
    final resultLabel = visit.serviceResultLabel?.trim();
    final resultNote = (visit.resultNote ?? '').trim();
    final flowServiceNotes =
        _isLongText(complaint) ||
        _isLongText(technicianNotes) ||
        _isLongText(resultNote);
    final conditions = conditionLines(visit);
    final flowConditions = conditions.any(_isLongText);
    final infoRows = headerInfoRows(visit);

    document.addPage(
      pw.MultiPage(
        maxPages: 20 + (photos.length + 1) ~/ 2,
        pageTheme: pw.PageTheme(
          theme: theme,
          margin: const pw.EdgeInsets.all(28),
        ),
        // Sabit yükseklik: tek sayfalık belge sade kalır (boş şerit), çok
        // sayfalı belgede her sayfada form kimliği ve sayfa no okunur.
        footer: (context) => pw.SizedBox(
          height: 18,
          child: context.pagesCount > 1
              ? pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Text(
                    '${infoRows[1].$1}: ${infoRows[1].$2}  |  '
                    '${infoRows[0].$1}: ${infoRows[0].$2}  |  '
                    'Sayfa ${context.pageNumber} / ${context.pagesCount}',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                )
              : null,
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
                  flex: 5,
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(
                        width: 54 * Branding.logoWideAspect,
                        height: 54,
                        child: pw.Image(logoImage, fit: pw.BoxFit.contain),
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
                  flex: 4,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey500),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        for (final row in infoRows) _infoRow(row.$1, row.$2),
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
            columnWidths: {
              0: const pw.FixedColumnWidth(100),
              1: const pw.FlexColumnWidth(),
            },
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
            columnWidths: {
              0: const pw.FixedColumnWidth(100),
              1: const pw.FlexColumnWidth(),
            },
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
              if (resultLabel != null && resultLabel.isNotEmpty)
                _tableTextRow('Servis Sonucu', resultLabel),
              if (!flowServiceNotes && resultNote.isNotEmpty)
                _tableTextRow(
                  'Sonu\u00e7 A\u00e7\u0131klamas\u0131',
                  resultNote,
                ),
              if (!flowServiceNotes) ...[
                _tableTextRow('Şikayet / Talep', complaint),
                _tableTextRow('Yapılan İşlem', technicianNotes),
              ],
            ],
          ),
          if (flowServiceNotes) ...[
            ..._flowingSection('Şikayet / Talep', [complaint]),
            ..._flowingSection('Yapılan İşlem', [technicianNotes]),
            if (resultNote.isNotEmpty)
              ..._flowingSection('Sonu\u00e7 A\u00e7\u0131klamas\u0131', [
                resultNote,
              ]),
          ],
          pw.SizedBox(height: 14),
          // Başlık satırı ile en az ilk kalem aynı sayfada kalsın.
          pw.NewPage(freeSpace: 120),
          _buildItemsTable(pricing.items),
          pw.SizedBox(height: 14),
          if (flowConditions) ...[
            ..._flowingSection('Notlar', conditions),
            pw.SizedBox(height: 14),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(flex: 3, child: pw.SizedBox()),
                pw.SizedBox(width: 16),
                pw.Expanded(flex: 2, child: _summaryTable(visit)),
              ],
            ),
          ] else
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _sectionTitle('Notlar'),
                      pw.Container(
                        width: double.infinity,
                        padding: const pw.EdgeInsets.all(12),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(color: PdfColors.grey600),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            for (final line in conditions) _conditionLine(line),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 16),
                pw.Expanded(flex: 2, child: _summaryTable(visit)),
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
          for (final (index, photo) in photos.indexed) ...[
            if (index.isEven) ...[
              pw.NewPage(),
              _sectionTitle('Servis Fotoğrafları'),
            ],
            pw.SizedBox(height: 12),
            pw.Text(
              'Fotoğraf ${photo.number}',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 4),
            pw.SizedBox(
              width: double.infinity,
              height: 302,
              child: pw.Image(
                pw.MemoryImage(photo.bytes),
                fit: pw.BoxFit.contain,
              ),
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
    List<ServiceVisitCustomerItemPricing> items,
  ) {
    final rows = <pw.TableRow>[
      pw.TableRow(
        // Devam sayfalarında başlık satırı yeniden basılır.
        repeat: true,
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
            _cell(item.materialName),
            _cell(item.formattedQuantity, align: pw.TextAlign.center),
          ],
        ),
      );
    }

    if (items.isEmpty) {
      rows.add(
        pw.TableRow(
          children: [
            _cell('-', align: pw.TextAlign.center),
            _cell('Malzeme kalemi bulunmuyor'),
            _cell('-', align: pw.TextAlign.center),
          ],
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey600),
      columnWidths: {
        0: const pw.FixedColumnWidth(28),
        1: const pw.FlexColumnWidth(),
        2: const pw.FixedColumnWidth(70),
      },
      children: rows,
    );
  }

  /// Uzun metin: başlık + paragraflar ayrı widget olarak akar; sayfa
  /// sonunda başlık yalnız kalmasın diye küçük bir boşluk payı istenir.
  static List<pw.Widget> _flowingSection(String title, List<String> blocks) => [
    pw.SizedBox(height: 14),
    pw.NewPage(freeSpace: 70),
    _sectionTitle(title),
    pw.SizedBox(height: 6),
    for (final block in blocks)
      for (final paragraph in block.split('\n')) ...[
        // span: tek uzun paragraf kalan sayfaya yazılır, sonraki sayfaya akar.
        pw.Text(
          paragraph,
          style: const pw.TextStyle(fontSize: 10),
          overflow: pw.TextOverflow.span,
        ),
        pw.SizedBox(height: 4),
      ],
  ];

  static pw.Widget _summaryTable(ServiceVisit visit) => pw.Table(
    border: pw.TableBorder.all(color: PdfColors.grey600),
    children: [
      for (final row in summaryRows(visit))
        _summaryRow(row.$1, row.$2, highlighted: row.$1 == totalLabel),
    ],
  );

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
          width: 78,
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
