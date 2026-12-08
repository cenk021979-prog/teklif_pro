import 'package:pdf/pdf.dart';

enum QuotePdfStyle {
  sade,
  kurumsal,
  teknik;

  static QuotePdfStyle fromString(String? value) {
    if (value == null) return QuotePdfStyle.kurumsal;
    switch (value.trim().toLowerCase()) {
      case 'sade':
        return QuotePdfStyle.sade;
      case 'teknik':
        return QuotePdfStyle.teknik;
      case 'kurumsal':
      default:
        return QuotePdfStyle.kurumsal;
    }
  }

  String get label {
    switch (this) {
      case QuotePdfStyle.sade:
        return 'Sade';
      case QuotePdfStyle.kurumsal:
        return 'Kurumsal';
      case QuotePdfStyle.teknik:
        return 'Teknik';
    }
  }

  String get description {
    switch (this) {
      case QuotePdfStyle.sade:
        return 'En kompakt: dolgusuz, yalnız ince yatay çizgiler, az renk';
      case QuotePdfStyle.kurumsal:
        return 'Yatay logo, renkli başlık bandı ve firma iletişim alt bilgisi';
      case QuotePdfStyle.teknik:
        return 'Model kodu ayrı satırda ve vurgulu, sık ızgaralı teknik tablo';
    }
  }

  QuotePdfThemeConfig get config {
    switch (this) {
      case QuotePdfStyle.sade:
        return const QuotePdfThemeConfig(
          name: 'Sade',
          primaryColor: PdfColor.fromInt(0xFF334155),
          headerBgColor: PdfColors.white,
          headerTextColor: PdfColor.fromInt(0xFF0F172A),
          tableHeaderBg: PdfColors.white,
          tableHeaderTextColor: PdfColor.fromInt(0xFF334155),
          gridColor: PdfColor.fromInt(0xFFCBD5E1),
          gridLineWidth: 0.3,
          alternateRowColor: null,
          bodyFontSize: 8.2,
          smallFontSize: 7.2,
          headerFontSize: 8.2,
          cellPadding: 3.5,
          rowVerticalPadding: 2.2,
          pageMargin: 26.0,
          showCompanyBox: false,
          showSignatureBlock: true,
          showTaxDetails: true,
          compactRows: true,
          minimal: true,
          logoHeight: 28,
        );
      case QuotePdfStyle.kurumsal:
        return const QuotePdfThemeConfig(
          name: 'Kurumsal',
          primaryColor: PdfColor.fromInt(0xFF1F5EA8),
          headerBgColor: PdfColor.fromInt(0xFF1F5EA8),
          headerTextColor: PdfColors.white,
          tableHeaderBg: PdfColor.fromInt(0xFF1F5EA8),
          tableHeaderTextColor: PdfColors.white,
          gridColor: PdfColor.fromInt(0xFFCBD5E1),
          gridLineWidth: 0.35,
          alternateRowColor: PdfColor.fromInt(0xFFF8FBFD),
          bodyFontSize: 8.5,
          smallFontSize: 7.5,
          headerFontSize: 9.0,
          cellPadding: 4.0,
          rowVerticalPadding: 2.8,
          pageMargin: 26.0,
          showCompanyBox: true,
          showSignatureBlock: true,
          showTaxDetails: true,
          compactRows: false,
          headerBand: true,
          showContactFooter: true,
          logoHeight: 40,
        );
      case QuotePdfStyle.teknik:
        return const QuotePdfThemeConfig(
          name: 'Teknik',
          primaryColor: PdfColor.fromInt(0xFF0B4F6C),
          headerBgColor: PdfColor.fromInt(0xFF243447),
          headerTextColor: PdfColors.white,
          tableHeaderBg: PdfColor.fromInt(0xFF243447),
          tableHeaderTextColor: PdfColors.white,
          gridColor: PdfColor.fromInt(0xFF94A3B8),
          gridLineWidth: 0.4,
          alternateRowColor: PdfColor.fromInt(0xFFF1F5F7),
          bodyFontSize: 7.8,
          smallFontSize: 6.8,
          headerFontSize: 8.2,
          cellPadding: 2.8,
          rowVerticalPadding: 2.0,
          pageMargin: 24.0,
          showCompanyBox: true,
          showSignatureBlock: true,
          showTaxDetails: true,
          compactRows: true,
          codeOnOwnLine: true,
          logoHeight: 30,
        );
    }
  }
}

class QuotePdfThemeConfig {
  final String name;
  final PdfColor primaryColor;
  final PdfColor headerBgColor;
  final PdfColor headerTextColor;
  final PdfColor tableHeaderBg;
  final PdfColor tableHeaderTextColor;
  final PdfColor gridColor;
  final double gridLineWidth;
  final PdfColor? alternateRowColor;
  final double bodyFontSize;
  final double smallFontSize;
  final double headerFontSize;
  final double cellPadding;

  /// Kalem tablosu satırlarının dikey iç boşluğu (genel [cellPadding]'den ayrı).
  final double rowVerticalPadding;
  final double pageMargin;
  final bool showCompanyBox;
  final bool showSignatureBlock;
  final bool showTaxDetails;
  final bool compactRows;

  /// Sade: dolgu yok, yalnız yatay ince çizgiler, düz bölüm başlıkları.
  final bool minimal;

  /// Kurumsal: başlık, vurgu renginde bant; logo beyaz çip üzerinde.
  final bool headerBand;

  /// Kurumsal: alt bilgide firma iletişim satırı.
  final bool showContactFooter;

  /// Teknik: model kodu ayrı, vurgulu satırda; açıklama altında.
  final bool codeOnOwnLine;

  /// Başlıktaki yatay logonun yüksekliği (pt).
  final double logoHeight;

  const QuotePdfThemeConfig({
    required this.name,
    required this.primaryColor,
    required this.headerBgColor,
    required this.headerTextColor,
    required this.tableHeaderBg,
    required this.tableHeaderTextColor,
    required this.gridColor,
    required this.gridLineWidth,
    this.alternateRowColor,
    required this.bodyFontSize,
    required this.smallFontSize,
    required this.headerFontSize,
    required this.cellPadding,
    required this.rowVerticalPadding,
    required this.pageMargin,
    required this.showCompanyBox,
    required this.showSignatureBlock,
    required this.showTaxDetails,
    required this.compactRows,
    this.minimal = false,
    this.headerBand = false,
    this.showContactFooter = false,
    this.codeOnOwnLine = false,
    this.logoHeight = 40,
  });
}
