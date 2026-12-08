import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/branding.dart';
import '../core/quantity_format.dart';
import '../models/customer.dart';
import '../models/product.dart';
import '../models/quote.dart';
import '../models/project_document.dart';
import 'pdf/quote_document_kind.dart';
import '../models/user.dart';
import 'pdf/quote_pdf_style.dart';

class QuoteDocumentService {
  static final DateFormat _dateFormat = DateFormat('dd.MM.yyyy', 'tr_TR');
  static final NumberFormat _currency = NumberFormat('#,##0.00', 'tr_TR');
  static late Future<ByteData> Function(String path) loadAsset;
  static Future<pw.ThemeData>? _themeFuture;
  static pw.ThemeData? _loadedTheme;

  /// Teklifin tek KDV anahtarı (kayıtlı `show_vat`). Ayrı bir istemci tarafı
  /// geçersiz kılma tutulmaz; belge her zaman kaydedilen değeri izler.
  static bool shouldShowVat(Quote quote) => quote.vatIncluded;

  static Future<Uint8List> buildQuotePdf({
    required Quote quote,
    required Customer? customer,
    required User? user,
    QuotePdfStyle style = QuotePdfStyle.kurumsal,
    QuoteDocumentKind kind = QuoteDocumentKind.offer,
    bool? showVat,
    bool isGudeWorkspace = false,
    Uint8List? companyLogo,
  }) async {
    final document = pw.Document();
    await _appendQuote(
      document,
      quote: quote,
      customer: customer,
      user: user,
      style: style,
      kind: kind,
      showVat: showVat ?? shouldShowVat(quote),
      isGudeWorkspace: isGudeWorkspace,
      companyLogo: companyLogo,
    );
    return document.save();
  }

  static Future<void> _appendQuote(
    pw.Document document, {
    required Quote quote,
    required Customer? customer,
    required User? user,
    required QuotePdfStyle style,
    required QuoteDocumentKind kind,
    bool isGudeWorkspace = false,
    Uint8List? companyLogo,
    String? sectionTitle,
    bool showVat = true,
  }) async {
    final logoImage = companyLogo == null ? null : pw.MemoryImage(companyLogo);
    final theme = await _loadTheme();
    final config = style.config;
    final companyName = user?.companyName?.trim() ?? '';
    final contactLine = [
      if ((user?.fullName ?? '').trim().isNotEmpty)
        'Hazırlayan: ${user!.fullName}',
      if ((user?.phone ?? '').trim().isNotEmpty) user!.phone!.trim(),
      if ((user?.email ?? '').trim().isNotEmpty) user!.email.trim(),
    ].join('  •  ');
    final companyFooterLine = [
      companyName,
      user?.phone,
      user?.email,
    ].whereType<String>().where((v) => v.trim().isNotEmpty).join('  •  ');
    final customerRows = customerFields(
      quote,
      customer,
      showTaxDetails: config.showTaxDetails,
    );
    final conditions = conditionTexts(quote, showVat: showVat);
    final gap = config.compactRows ? 6.0 : 8.0;

    document.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          theme: theme,
          margin: pw.EdgeInsets.all(config.pageMargin),
        ),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 4),
          padding: config.showContactFooter
              ? const pw.EdgeInsets.only(top: 3)
              : pw.EdgeInsets.zero,
          decoration: config.showContactFooter
              ? pw.BoxDecoration(
                  border: pw.Border(
                    top: pw.BorderSide(color: config.primaryColor, width: 0.8),
                  ),
                )
              : null,
          child: pw.Row(
            children: [
              if (config.showContactFooter)
                pw.Expanded(
                  child: pw.Text(
                    companyFooterLine,
                    maxLines: 1,
                    style: pw.TextStyle(
                      fontSize: config.smallFontSize,
                      color: config.primaryColor,
                    ),
                  ),
                )
              else
                pw.Spacer(),
              pw.Text(
                '${kind.heading} • ${quote.quoteCode ?? '-'} • Sayfa ${context.pageNumber} / ${context.pagesCount}',
                style: pw.TextStyle(
                  fontSize: config.smallFontSize,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
        ),
        build: (context) => [
          _buildHeader(
            config: config,
            logo: logoImage,
            companyName: companyName,
            isGudeWorkspace: isGudeWorkspace,
            contactLine: contactLine,
            kind: kind,
            quote: quote,
          ),
          pw.SizedBox(height: gap - 2),
          pw.Text(
            sectionTitle ?? quote.title,
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          if (sectionTitle != null)
            pw.Text(quote.title, style: pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 4),
          _buildMetaStrip(quote, config),
          pw.SizedBox(height: gap),
          _sectionTitle('Müşteri Bilgileri', config),
          _buildCustomerBlock(customerRows, config),
          pw.SizedBox(height: gap),
          if (config.codeOnOwnLine) ...[
            _sectionTitle('Teknik ürün ve hizmet dökümü', config),
            _technicalSchedule(quote.items, config),
            pw.SizedBox(height: gap),
            _sectionTitle('Fiyat çizelgesi', config),
          ],
          _buildItemsTable(quote.items, config, showVat: showVat),
          pw.SizedBox(height: gap),
          ..._buildFooterBlocks(
            quote: quote,
            config: config,
            showVat: showVat,
            conditions: conditions,
          ),
        ],
      ),
    );
  }

  /// Müşteri bloğu alanları: kaydedilmiş teklif snapshot'ı önce, yalnız boşsa
  /// (legacy) canlı müşteri kartı. Excel ve e-posta ile aynı kural.
  static List<({String label, String value})> customerFields(
    Quote quote,
    Customer? customer, {
    bool showTaxDetails = true,
  }) {
    String pick(String? snapshot, String? live) =>
        preferSnapshotText(snapshot, live)?.trim() ?? '-';
    final email = preferSnapshotText(quote.customerEmail, customer?.email);
    final taxOffice = preferSnapshotText(
      quote.customerTaxOffice,
      customer?.taxOffice,
    );
    final taxNumber = preferSnapshotText(
      quote.customerTaxNumber,
      customer?.taxNumber,
    );
    final taxText = [
      if (taxOffice != null) 'VD: ${taxOffice.trim()}',
      if (taxNumber != null) 'VN: ${taxNumber.trim()}',
    ].join(' - ');
    return [
      (
        label: 'Firma Adı',
        value: pick(quote.customerCompanyName, customer?.companyName),
      ),
      (
        label: 'Yetkili',
        value: pick(quote.customerContactName, customer?.contactName),
      ),
      (label: 'Telefon', value: pick(quote.customerPhone, customer?.phone)),
      if (email != null && email.trim().isNotEmpty)
        (label: 'E-posta', value: email.trim()),
      if (showTaxDetails && taxText.isNotEmpty)
        (label: 'Vergi Bilgisi', value: taxText),
      (label: 'Adres', value: pick(quote.customerAddress, customer?.address)),
    ];
  }

  static pw.Widget _buildHeader({
    required QuotePdfThemeConfig config,
    required pw.MemoryImage? logo,
    required String companyName,
    required bool isGudeWorkspace,
    required String contactLine,
    required QuoteDocumentKind kind,
    required Quote quote,
  }) {
    final logoSize = config.logoHeight;
    final band = config.headerBand;
    final ink = config.primaryColor;
    final logoBox = logo == null
        ? null
        : pw.SizedBox(
            width: logoSize * 166 / 90,
            height: logoSize,
            child: pw.Image(logo, fit: pw.BoxFit.contain),
          );
    return pw.Container(
      padding: pw.EdgeInsets.symmetric(
        horizontal: config.showCompanyBox ? 10 : 0,
        vertical: config.compactRows ? 6 : 8,
      ),
      decoration: pw.BoxDecoration(
        color: band ? const PdfColor.fromInt(0xFFE3EFF6) : null,
        border: band
            ? null
            : config.showCompanyBox
            ? pw.Border.all(
                color: config.gridColor,
                width: config.gridLineWidth,
              )
            : pw.Border(
                bottom: pw.BorderSide(
                  color: config.primaryColor,
                  width: config.minimal ? 0.6 : 1.2,
                ),
              ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (logoBox != null) ...[logoBox, pw.SizedBox(width: 10)],
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  companyName,
                  style: pw.TextStyle(
                    fontSize: config.compactRows ? 13.5 : 14.5,
                    fontWeight: pw.FontWeight.bold,
                    color: ink,
                  ),
                ),
                if (isGudeWorkspace)
                  pw.Text(
                    Branding.companyTagline,
                    style: pw.TextStyle(
                      fontSize: config.smallFontSize,
                      color: ink,
                    ),
                  ),
                pw.SizedBox(height: 2),
                pw.Text(
                  contactLine,
                  style: pw.TextStyle(
                    fontSize: config.smallFontSize + 1,
                    color: ink,
                  ),
                ),
                if (isGudeWorkspace) ...[
                  pw.Text(
                    Branding.companyAddress,
                    style: pw.TextStyle(
                      fontSize: config.smallFontSize,
                      color: ink,
                    ),
                  ),
                  pw.Text(
                    Branding.website,
                    style: pw.TextStyle(
                      fontSize: config.smallFontSize,
                      color: ink,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                kind.heading,
                style: pw.TextStyle(
                  fontSize: config.compactRows ? 16 : 17,
                  fontWeight: pw.FontWeight.bold,
                  color: ink,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '${kind == QuoteDocumentKind.proforma ? 'Kaynak Teklif' : 'Teklif No'}: ${quote.quoteCode ?? '-'}',
                style: pw.TextStyle(
                  fontSize: config.bodyFontSize,
                  fontWeight: pw.FontWeight.bold,
                  color: ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Tarih / geçerlilik / kur bilgileri tek şeritte (eskiden 5–7 satırlık kutu).
  static pw.Widget _buildMetaStrip(Quote quote, QuotePdfThemeConfig config) {
    String rate(double value, DateTime? date) =>
        '${_currency.format(value)}${date == null ? '' : ' (${_formatDate(date)})'}';
    final items = <(String, String)>[
      ('Tarih', _formatDate(quote.issuedAt ?? quote.createdAt)),
      (
        'Geçerlilik',
        quote.validUntil == null ? '-' : _formatDate(quote.validUntil!),
      ),
      (
        'USD/TRY',
        quote.hasExchangeRate
            ? rate(quote.exchangeRate!, quote.exchangeRateDate)
            : '-',
      ),
      if (quote.eurExchangeRate != null)
        ('EUR/TRY', rate(quote.eurExchangeRate!, quote.eurExchangeRateDate)),
    ];
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: pw.BoxDecoration(
        color: config.alternateRowColor ?? const PdfColor.fromInt(0xFFF8FAFC),
        border: pw.Border.all(
          color: config.gridColor,
          width: config.gridLineWidth,
        ),
      ),
      child: pw.Wrap(
        spacing: 18,
        runSpacing: 2,
        children: [
          for (final (label, value) in items)
            pw.RichText(
              text: pw.TextSpan(
                style: pw.TextStyle(fontSize: config.bodyFontSize),
                children: [
                  pw.TextSpan(
                    text: '$label: ',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.TextSpan(text: value),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static pw.Widget _keyValue(
    ({String label, String value}) field,
    QuotePdfThemeConfig config,
  ) => pw.RichText(
    text: pw.TextSpan(
      style: pw.TextStyle(fontSize: config.bodyFontSize),
      children: [
        pw.TextSpan(
          text: '${field.label}: ',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
        pw.TextSpan(text: field.value),
      ],
    ),
  );

  /// İki kolonlu müşteri bloğu; adres tam genişlikte son satırda.
  static pw.Widget _buildCustomerBlock(
    List<({String label, String value})> fields,
    QuotePdfThemeConfig config,
  ) {
    final paired = fields.where((f) => f.label != 'Adres').toList();
    final address = fields.where((f) => f.label == 'Adres').toList();
    final rows = <pw.Widget>[
      for (var i = 0; i < paired.length; i += 2)
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: _keyValue(paired[i], config)),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: i + 1 < paired.length
                  ? _keyValue(paired[i + 1], config)
                  : pw.SizedBox(),
            ),
          ],
        ),
      for (final f in address) _keyValue(f, config),
    ];
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(
          color: config.gridColor,
          width: config.gridLineWidth,
        ),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) pw.SizedBox(height: 2.5),
            rows[i],
          ],
        ],
      ),
    );
  }

  /// Kısa koşul cümlelerini bir arada tutulan gruplara ayırır (her biri ayrı
  /// paragraf yerine yan yana akar); uzun cümle tek başına bir grup olur.
  static List<List<String>> packConditionLines(
    List<String> lines, {
    int shortLimit = 52,
  }) {
    final groups = <List<String>>[];
    var run = <String>[];
    void flush() {
      if (run.isNotEmpty) {
        groups.add(run);
        run = <String>[];
      }
    }

    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      if (line.length <= shortLimit) {
        run.add(line.trim());
      } else {
        flush();
        groups.add([line.trim()]);
      }
    }
    flush();
    return groups;
  }

  static pw.Widget _totalsBlock(
    Quote quote,
    QuotePdfThemeConfig config,
    bool showVat, {
    double width = 236,
  }) => pw.SizedBox(
    width: width,
    child: pw.Table(
      border: pw.TableBorder.all(
        color: config.gridColor,
        width: config.gridLineWidth,
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(),
        1: pw.IntrinsicColumnWidth(),
      },
      children: [
        for (final e in summaryEntries(quote, showVat: showVat))
          _summaryRow(
            e.label,
            e.value,
            config,
            currency: e.currency,
            highlighted: e.highlighted,
          ),
      ],
    ),
  );

  static pw.Widget _conditionParagraph(
    List<String> group,
    QuotePdfThemeConfig config,
  ) {
    final style = pw.TextStyle(fontSize: config.bodyFontSize);
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: group.length == 1
          ? pw.Text(group.first, style: style)
          : pw.Wrap(
              spacing: 14,
              runSpacing: 1.5,
              children: [for (final text in group) pw.Text(text, style: style)],
            ),
    );
  }

  /// Açıklamalar + toplamlar + imza. Kısa koşullarda yan yana tek blok
  /// (parçalanmaz); uzun koşullarda toplamlar tek blok, koşullar satır satır
  /// sayfaya akar ve imza son paragrafla birlikte kalır.
  static List<pw.Widget> _buildFooterBlocks({
    required Quote quote,
    required QuotePdfThemeConfig config,
    required bool showVat,
    required List<String> conditions,
  }) {
    final packed = packConditionLines(conditions);
    final totalChars = packed.fold<int>(
      0,
      (sum, group) => sum + group.fold<int>(0, (n, t) => n + t.length),
    );
    final stacked = totalChars > 650 || packed.length > 8;
    final signature = config.showSignatureBlock
        ? pw.Padding(
            padding: pw.EdgeInsets.only(top: config.compactRows ? 12 : 16),
            child: pw.Row(
              children: [
                pw.Expanded(child: _signatureBlock('Firma Yetkilisi', config)),
                pw.SizedBox(width: 30),
                pw.Expanded(child: _signatureBlock('Müşteri Onayı', config)),
              ],
            ),
          )
        : null;

    if (!stacked) {
      return [
        // Container: MultiPage bu bloğu sayfalar arasında bölmez (Column bölerdi).
        pw.Container(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _sectionTitle('Açıklamalar ve Koşullar', config),
                        pw.Container(
                          width: double.infinity,
                          padding: const pw.EdgeInsets.fromLTRB(8, 5, 8, 2),
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(
                              color: config.gridColor,
                              width: config.gridLineWidth,
                            ),
                          ),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              for (final p in packed)
                                _conditionParagraph(p, config),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  _totalsBlock(quote, config, showVat),
                ],
              ),
              ?signature,
            ],
          ),
        ),
      ];
    }

    final lastIndex = packed.length - 1;
    return [
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: _totalsBlock(quote, config, showVat),
      ),
      pw.SizedBox(height: 8),
      _sectionTitle('Açıklamalar ve Koşullar', config),
      pw.SizedBox(height: 3),
      for (var i = 0; i < lastIndex; i++)
        _conditionParagraph(packed[i], config),
      if (packed.isNotEmpty)
        pw.Container(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _conditionParagraph(packed[lastIndex], config),
              ?signature,
            ],
          ),
        )
      else
        ?signature,
    ];
  }

  static Future<Uint8List> buildProjectPdf({
    required ProjectDocument snapshot,
    required User? user,
    QuotePdfStyle style = QuotePdfStyle.kurumsal,
    QuoteDocumentKind kind = QuoteDocumentKind.offer,
  }) async {
    if (snapshot.sections.isEmpty) {
      throw ArgumentError('Belge için en az bir aktif alt teklif gereklidir.');
    }
    final project = snapshot.project;
    final document = pw.Document();
    final config = style.config;
    final theme = await _loadTheme();
    // Her alt teklif kendi KDV anahtarıyla toplanır (müşteriye görünen toplam).
    final totalTry = snapshot.sections.fold(
      0.0,
      (v, s) => v + s.quote.customerTotal,
    );
    final totalUsd = snapshot.sections.fold(
      0.0,
      (v, s) => v + s.quote.customerTotalUsd,
    );
    final sectionNativeTotals = <String, double>{};
    for (final section in snapshot.sections) {
      section.quote.nativeNetTotals.forEach(
        (currency, value) => sectionNativeTotals.update(
          currency,
          (current) => current + value,
          ifAbsent: () => value,
        ),
      );
    }
    document.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          theme: theme,
          margin: pw.EdgeInsets.all(config.pageMargin),
        ),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Proje #${project.id} • ${kind.heading} • Sayfa ${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(fontSize: config.smallFontSize),
          ),
        ),
        build: (_) => [
          pw.Text(
            user?.companyName ?? Branding.companyName,
            style: pw.TextStyle(fontSize: 15, color: config.primaryColor),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            kind == QuoteDocumentKind.proforma
                ? 'PROJE PROFORMA'
                : 'PROJE TEKLİFİ',
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text(project.title, style: pw.TextStyle(fontSize: 16)),
          pw.SizedBox(height: 10),
          pw.Text(
            'Proje #${project.id} • ${project.statusLabel}${project.isActive ? '' : ' • Arşiv'}',
          ),
          pw.Text(
            'Müşteri: ${snapshot.sections.first.quote.customerCompanyName ?? '-'}',
          ),
          if ((project.description ?? '').isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text(project.description!),
          ],
          pw.SizedBox(height: 18),
          _sectionTitle('Alt Teklif Özeti', config),
          pw.Table(
            border: pw.TableBorder.all(
              color: config.gridColor,
              width: config.gridLineWidth,
            ),
            columnWidths: const {
              0: pw.FixedColumnWidth(22),
              1: pw.FlexColumnWidth(3),
              2: pw.FlexColumnWidth(2),
              3: pw.FlexColumnWidth(1.6),
              4: pw.FlexColumnWidth(1.8),
            },
            children: [
              pw.TableRow(
                repeat: true,
                decoration: pw.BoxDecoration(color: config.tableHeaderBg),
                children: [
                  for (final text in [
                    'No',
                    'Bölüm',
                    'Teklif / Durum',
                    'USD karşılığı',
                    'TL karşılığı',
                  ])
                    _headerCell(text, config),
                ],
              ),
              for (var i = 0; i < snapshot.sections.length; i++)
                pw.TableRow(
                  children: [
                    _cell('${i + 1}', config),
                    _cell(snapshot.sections[i].title, config),
                    _cell(
                      '${snapshot.sections[i].quote.quoteCode ?? '-'}\n${snapshot.sections[i].quote.statusLabel}',
                      config,
                    ),
                    _cell(
                      _currency.format(
                        snapshot.sections[i].quote.customerTotalUsd,
                      ),
                      config,
                      align: pw.TextAlign.right,
                    ),
                    _cell(
                      _currency.format(
                        snapshot.sections[i].quote.customerTotal,
                      ),
                      config,
                      align: pw.TextAlign.right,
                    ),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Table(
            border: pw.TableBorder.all(
              color: config.gridColor,
              width: config.gridLineWidth,
            ),
            children: [
              for (final entry in sectionNativeTotals.entries)
                _summaryRow(
                  '${entry.key} kalemleri (KDV hariç)',
                  entry.value,
                  config,
                  currency: entry.key,
                ),
              _summaryRow(
                'Genel Toplam (USD karşılığı)',
                totalUsd,
                config,
                currency: 'USD',
              ),
              _summaryRow(
                'Genel Toplam (TL)',
                totalTry,
                config,
                highlighted: true,
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text(project.totalsNote, style: pw.TextStyle(fontSize: 9)),
          if (project.missingExchangeRateCount > 0)
            pw.Text(
              '${project.missingExchangeRateCount} alt teklifin kuru eksik; TL toplamı eksiktir.',
              style: pw.TextStyle(fontSize: 10, color: PdfColors.red700),
            ),
          if (project.excludedQuoteCount > 0)
            pw.Text(
              '${project.excludedQuoteCount} pasif alt teklif bu belgede ve toplamlarda yer almaz.',
              style: pw.TextStyle(fontSize: 9),
            ),
          pw.SizedBox(height: 10),
          pw.Text(
            'Her alt teklifin kayıtlı fiyatı, müşteri bilgisi ve kuru kendi bölümünde gösterilir.',
            style: pw.TextStyle(fontSize: 9),
          ),
        ],
      ),
    );
    for (var i = 0; i < snapshot.sections.length; i++) {
      final section = snapshot.sections[i];
      await _appendQuote(
        document,
        quote: section.quote,
        customer: null,
        user: user,
        style: style,
        kind: kind,
        sectionTitle: '${i + 1}. ${section.title}',
        showVat: shouldShowVat(section.quote),
      );
    }
    return document.save();
  }

  static List<String> itemTableHeaders({bool showVat = true}) => [
    'No',
    'Ürün / Hizmet',
    'Miktar',
    'Net birim fiyat',
    'Net kalem tutarı',
    if (showVat) 'KDV',
    'Net tutar TL',
  ];

  /// Toplamlar bloğunun tek kaynağı: PDF satırlarını ve [summaryRowLabels]
  /// sözleşmesini besler.
  /// Satır tutarları ve para birimi grupları her zaman KDV hariçtir.
  /// KDV açık: ara toplam + KDV + genel toplam (KDV bir kez eklenir).
  /// KDV kapalı: genel toplam KDV hariçtir; KDV hiçbir satıra eklenmez.
  static List<({String label, double value, String currency, bool highlighted})>
  summaryEntries(Quote quote, {required bool showVat}) {
    final currencies = quote.items.map((item) => item.priceCurrency).toSet();
    final primary = currencies.length == 1
        ? currencies.single
        : quote.displayCurrency;
    final currency = ['USD', 'EUR', 'TRY'].contains(primary) ? primary : 'TRY';
    final net = switch (currency) {
      'USD' => quote.subtotalUsd,
      'EUR' when currencies.length == 1 => quote.nativeNetTotals['EUR']!,
      'EUR' when (quote.eurExchangeRate ?? 0) > 0 =>
        quote.subtotal / quote.eurExchangeRate!,
      _ => quote.subtotal,
    };
    final gross = switch (currency) {
      'USD' => quote.totalAmountUsd,
      'EUR' when (quote.eurExchangeRate ?? 0) > 0 =>
        net + quote.vatTotal / quote.eurExchangeRate!,
      'EUR' =>
        net +
            quote.items.fold<double>(
              0,
              (sum, i) => sum + i.nativeSubtotal * i.vatRate / 100,
            ),
      _ => quote.totalAmount,
    };
    final vat = currency == 'USD'
        ? quote.vatTotalUsd
        : currency == 'TRY'
        ? quote.vatTotal
        : gross - net;
    return [
      if (currencies.length > 1)
        for (final e in quote.nativeNetTotals.entries)
          (
            label: '${e.key} kalemleri (net)',
            value: e.value,
            currency: e.key,
            highlighted: false,
          ),
      if (showVat) ...[
        (
          label: 'Ara toplam',
          value: net,
          currency: currency,
          highlighted: false,
        ),
        (label: 'KDV', value: vat, currency: currency, highlighted: false),
      ],
      (
        label: showVat
            ? 'Genel toplam (KDV dahil)'
            : 'Genel toplam (KDV hariç)',
        value: showVat ? gross : net,
        currency: currency,
        highlighted: true,
      ),
      if (currency != 'TRY')
        (
          label: 'TL karşılığı',
          value: showVat ? quote.totalAmount : quote.subtotal,
          currency: 'TRY',
          highlighted: false,
        ),
    ];
  }

  static List<String> summaryRowLabels(Quote quote, {bool? showVat}) {
    final effectiveShowVat = showVat ?? shouldShowVat(quote);
    return [
      for (final e in summaryEntries(quote, showVat: effectiveShowVat)) e.label,
    ];
  }

  /// KDV cümleleri; bir belgede yalnız biri bulunur.
  static const vatIncludedText =
      'Kalem fiyatları KDV hariçtir. Genel toplama KDV dahildir.';
  static const vatExcludedText = 'Fiyatlar KDV hariçtir.';

  static List<String> conditionTexts(Quote quote, {bool? showVat}) {
    final effectiveShowVat = showVat ?? shouldShowVat(quote);
    return [
      effectiveShowVat ? vatIncludedText : vatExcludedText,
      'TL tutarlar teklifin kayıtlı kuruyla hesaplanmıştır.',
      if (quote.eurExchangeRate != null)
        'EUR kur kaynağı: ${quote.eurExchangeRateSource ?? '-'}',
      if ((quote.exchangeRateSource ?? '').trim().isNotEmpty)
        'Uygulanan kur kaynağı: ${quote.exchangeRateSource}.',
      if ((quote.deliveryTime ?? '').trim().isNotEmpty)
        'Teslimat süresi: ${quote.deliveryTime}.',
      if ((quote.paymentTerms ?? '').trim().isNotEmpty)
        'Ödeme: ${quote.paymentTerms}.',
      if (quote.validUntil != null)
        'Teklif geçerlilik süresi: ${_formatDate(quote.validUntil!)}.',
      if ((quote.termsAndConditions ?? '').trim().isNotEmpty)
        ..._documentNotes(quote.termsAndConditions!),
      if ((quote.notes ?? '').trim().isNotEmpty)
        ..._documentNotes(quote.notes!),
    ];
  }

  static Iterable<String> _documentNotes(String text) sync* {
    final boilerplate = RegExp(
      r'(?:^|(?<=[.!?\n]))\s*(?:(?:genel toplam(?:a)?|fiyatlar(?:a|ımız|imiz)?|tutarlar(?:a)?)\s+)?(?:%\s*\d+(?:[.,]\d+)?\s*)?kdv\s+(?:d[aâ]hil(?:dir)?|hariç(?:tir)?|içerir|içermez)\s*(?:[.!]|$)',
      caseSensitive: false,
      multiLine: true,
    );
    final result = text.replaceAll(boilerplate, ' ').trim();
    if (result.isNotEmpty) yield result;
  }

  static Future<pw.ThemeData> _loadTheme() {
    // Once loaded, return the value through the caller's async zone rather than
    // reusing the initialization Future (which can belong to a completed zone).
    final theme = _loadedTheme;
    if (theme != null) return Future.value(theme);
    return _themeFuture ??= () async {
      final baseFont = pw.Font.ttf(
        await loadAsset('assets/fonts/noto/NotoSans-Regular.ttf'),
      );
      final boldFont = pw.Font.ttf(
        await loadAsset('assets/fonts/noto/NotoSans-Bold.ttf'),
      );
      return _loadedTheme = pw.ThemeData.withFont(
        base: baseFont,
        bold: boldFont,
      );
    }();
  }

  /// Ürün hücresinin içeriği: model kodu + açıklama satırları. Kod, açıklamanın
  /// ilk satırıyla aynıysa tekrar edilmez.
  static ({String code, List<String> lines}) productCellParts(
    String? productCode,
    String description,
  ) {
    final code = formatProductCode(productCode, description);
    final formatted = formatDescription(description);
    final lines = formatted == '-' ? <String>[] : formatted.split('\n');
    if (code != '-' &&
        lines.isNotEmpty &&
        _normalizeForDedup(lines.first) == _normalizeForDedup(code)) {
      lines.removeAt(0);
    }
    return (code: code, lines: lines);
  }

  static pw.Widget _productCell(QuoteItem item, QuotePdfThemeConfig config) {
    final parts = productCellParts(item.productCode, item.description);
    final vPad = config.rowVerticalPadding;
    final extraStyle = pw.TextStyle(
      fontSize: config.bodyFontSize - 0.4,
      color: PdfColors.grey800,
    );
    final children = <pw.Widget>[];
    if (parts.code == '-' && parts.lines.isEmpty) {
      children.add(
        pw.Text('-', style: pw.TextStyle(fontSize: config.bodyFontSize)),
      );
    } else if (parts.code == '-') {
      children.add(
        pw.Text(
          parts.lines.first,
          style: pw.TextStyle(fontSize: config.bodyFontSize),
        ),
      );
    } else if (config.codeOnOwnLine) {
      // Teknik: model kodu kendi satırında, vurgulu; açıklama altında tam.
      children.add(
        pw.Text(
          parts.code,
          style: pw.TextStyle(
            fontSize: config.bodyFontSize + 0.6,
            fontWeight: pw.FontWeight.bold,
            color: config.primaryColor,
          ),
        ),
      );
      for (final line in parts.lines) {
        children.add(
          pw.Text(line, style: pw.TextStyle(fontSize: config.bodyFontSize)),
        );
      }
    } else {
      // Model kodu kalın, kısa adla aynı satırda.
      children.add(
        pw.RichText(
          text: pw.TextSpan(
            style: pw.TextStyle(fontSize: config.bodyFontSize),
            children: [
              pw.TextSpan(
                text: parts.code,
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  color: config.compactRows
                      ? config.primaryColor
                      : PdfColors.black,
                ),
              ),
              if (parts.lines.isNotEmpty)
                pw.TextSpan(text: '  ${parts.lines.first}'),
            ],
          ),
        ),
      );
    }
    // İlk satır yukarıda kullanıldı; kalan teknik satırlar daha sönük yazılır.
    if (!(config.codeOnOwnLine && parts.code != '-')) {
      for (final line in parts.lines.skip(1)) {
        children.add(pw.Text(line, style: extraStyle));
      }
    }
    return pw.Padding(
      padding: pw.EdgeInsets.symmetric(horizontal: 5, vertical: vPad),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  static pw.Widget _numCell(
    String text,
    QuotePdfThemeConfig config, {
    pw.TextAlign align = pw.TextAlign.right,
    bool bold = false,
  }) => pw.Padding(
    padding: pw.EdgeInsets.symmetric(
      horizontal: 5,
      vertical: config.rowVerticalPadding,
    ),
    child: pw.Text(
      text,
      textAlign: align,
      softWrap: false,
      style: pw.TextStyle(
        fontSize: config.bodyFontSize,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    ),
  );

  static pw.Widget _itemHeaderCell(
    String text,
    QuotePdfThemeConfig config, {
    pw.TextAlign align = pw.TextAlign.right,
  }) => pw.Padding(
    padding: pw.EdgeInsets.symmetric(
      horizontal: 5,
      vertical: config.rowVerticalPadding + 1.5,
    ),
    child: pw.Text(
      text,
      textAlign: align,
      softWrap: false,
      style: pw.TextStyle(
        color: config.tableHeaderTextColor,
        fontSize: config.headerFontSize,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );

  static pw.Widget _technicalSchedule(
    List<QuoteItem> items,
    QuotePdfThemeConfig config,
  ) {
    final rows = <pw.TableRow>[
      pw.TableRow(
        repeat: true,
        decoration: pw.BoxDecoration(color: config.tableHeaderBg),
        children: [
          for (final label in [
            'No',
            'Model / kod',
            'Ürün ve teknik açıklama',
            'Miktar',
          ])
            _itemHeaderCell(label, config, align: pw.TextAlign.left),
        ],
      ),
    ];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final parts = productCellParts(item.productCode, item.description);
      final details = parts.lines.isEmpty ? [parts.code] : parts.lines;
      for (var j = 0; j < details.length; j++) {
        rows.add(
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isEven ? PdfColors.white : config.alternateRowColor,
            ),
            children: [
              for (final value in [
                j == 0 ? '${i + 1}' : '',
                j == 0 ? parts.code : '',
                details[j],
                j == 0 ? formatQuantity(item.quantity, unit: item.unit) : '',
              ])
                _cell(value, config),
            ],
          ),
        );
      }
    }
    return pw.Table(
      columnWidths: {
        0: const pw.FixedColumnWidth(25),
        1: const pw.FlexColumnWidth(1),
        2: const pw.FlexColumnWidth(2.7),
        3: const pw.FixedColumnWidth(50),
      },
      border: pw.TableBorder.all(
        color: config.gridColor,
        width: config.gridLineWidth,
      ),
      children: rows,
    );
  }

  static pw.Widget _buildItemsTable(
    List<QuoteItem> items,
    QuotePdfThemeConfig config, {
    bool showVat = true,
  }) {
    final headers = itemTableHeaders(showVat: showVat);
    // No / Ürün sola-ortaya, sayısal kolonlar sağa hizalı.
    final headerAligns = <pw.TextAlign>[
      pw.TextAlign.center,
      pw.TextAlign.left,
      pw.TextAlign.right,
      pw.TextAlign.right,
      pw.TextAlign.right,
      if (showVat) pw.TextAlign.center,
      pw.TextAlign.right,
    ];
    final rows = <pw.TableRow>[
      pw.TableRow(
        repeat: true,
        decoration: pw.BoxDecoration(color: config.tableHeaderBg),
        children: [
          for (var c = 0; c < headers.length; c++)
            _itemHeaderCell(headers[c], config, align: headerAligns[c]),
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
          verticalAlignment: pw.TableCellVerticalAlignment.middle,
          children: [
            _numCell('${i + 1}', config, align: pw.TextAlign.center),
            if (config.codeOnOwnLine)
              _cell(
                productCellParts(item.productCode, item.description).code == '-'
                    ? item.description.split('\n').first
                    : productCellParts(item.productCode, item.description).code,
                config,
              )
            else
              _productCell(item, config),
            _numCell(formatQuantity(item.quantity, unit: item.unit), config),
            _numCell(
              '${_currency.format(item.nativeUnitPrice)} ${item.priceCurrency}',
              config,
            ),
            _numCell(
              '${_currency.format(item.nativeNetLineTotal)} ${item.priceCurrency}',
              config,
            ),
            if (showVat)
              _numCell(
                '%${item.vatRate.toStringAsFixed(0)}',
                config,
                align: pw.TextAlign.center,
              ),
            _numCell(
              '${_currency.format(item.netLineTotal)} ₺',
              config,
              bold: true,
            ),
          ],
        ),
      );
    }

    // Sayısal kolonlar içerik kadar (kırılma yok); kalan alan ürün kolonunda.
    final lastColumn = showVat ? 6 : 5;
    final rule = pw.BorderSide(
      color: config.gridColor,
      width: config.gridLineWidth,
    );
    return pw.Table(
      border: config.minimal
          ? pw.TableBorder(
              top: pw.BorderSide(
                color: config.primaryColor,
                width: config.gridLineWidth * 2,
              ),
              bottom: rule,
              horizontalInside: rule,
            )
          : pw.TableBorder.all(
              color: config.gridColor,
              width: config.gridLineWidth,
            ),
      columnWidths: {
        0: const pw.FixedColumnWidth(24),
        1: const pw.FlexColumnWidth(),
        2: const pw.IntrinsicColumnWidth(),
        3: const pw.IntrinsicColumnWidth(),
        4: const pw.IntrinsicColumnWidth(),
        if (showVat) 5: const pw.IntrinsicColumnWidth(),
        lastColumn: const pw.IntrinsicColumnWidth(),
      },
      children: rows,
    );
  }

  static pw.Widget _sectionTitle(String text, QuotePdfThemeConfig config) =>
      config.minimal
      ? pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.only(bottom: 1.5),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: config.gridColor, width: 0.5),
            ),
          ),
          child: pw.Text(
            text.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase(),
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: config.headerFontSize - 0.5,
              color: config.primaryColor,
              letterSpacing: 0.4,
            ),
          ),
        )
      : pw.Container(
          width: double.infinity,
          padding: pw.EdgeInsets.symmetric(
            horizontal: 8,
            vertical: config.compactRows ? 2.5 : 3,
          ),
          decoration: pw.BoxDecoration(
            color: config.tableHeaderBg == const PdfColor.fromInt(0xFF1F5EA8)
                ? const PdfColor.fromInt(0xFFECECEC)
                : (config.alternateRowColor ??
                      const PdfColor.fromInt(0xFFF1F5F9)),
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

  static pw.TableRow _summaryRow(
    String label,
    double value,
    QuotePdfThemeConfig config, {
    bool highlighted = false,
    String currency = 'TRY',
  }) {
    final color = highlighted ? PdfColors.white : PdfColors.black;
    final size = highlighted ? config.bodyFontSize + 1.2 : config.bodyFontSize;
    pw.Widget cell(String text, pw.TextAlign align) => pw.Padding(
      padding: pw.EdgeInsets.symmetric(
        horizontal: 5,
        vertical: highlighted
            ? config.rowVerticalPadding + 1.2
            : config.rowVerticalPadding,
      ),
      child: pw.Text(
        text,
        textAlign: align,
        softWrap: false,
        style: pw.TextStyle(
          fontSize: size,
          fontWeight: pw.FontWeight.bold,
          color: color,
        ),
      ),
    );
    return pw.TableRow(
      decoration: highlighted
          ? pw.BoxDecoration(color: config.primaryColor)
          : null,
      children: [
        cell(label, pw.TextAlign.left),
        cell(
          '${_currency.format(value)} ${currency == 'TRY' ? '₺' : currency}',
          pw.TextAlign.right,
        ),
      ],
    );
  }

  static pw.Widget _signatureBlock(String title, QuotePdfThemeConfig config) =>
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
          pw.SizedBox(height: config.compactRows ? 16 : 20),
          pw.Container(
            height: 1,
            decoration: pw.BoxDecoration(color: config.gridColor),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            'İmza / Kaşe',
            style: pw.TextStyle(
              fontSize: config.smallFontSize,
              color: PdfColors.grey700,
            ),
          ),
        ],
      );

  static pw.Widget _headerCell(String text, QuotePdfThemeConfig config) =>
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
  }) => pw.Padding(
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
      final alreadyExists = deduped.any(
        (existing) => _normalizeForDedup(existing) == norm,
      );
      if (!alreadyExists) {
        deduped.add(line);
      }
    }
    return deduped.isEmpty ? '-' : deduped.join('\n');
  }
}
