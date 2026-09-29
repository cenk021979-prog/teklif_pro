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
        return 'Ferah yerleşim, ince ayraçlar ve sade başlık';
      case QuotePdfStyle.kurumsal:
        return 'Firma kimliği, kurumsal mavi başlık ve dengeli düzen';
      case QuotePdfStyle.teknik:
        return 'Kompakt satırlar, belirgin ürün kodları ve teknik doküman düzeni';
    }
  }

  QuotePdfThemeConfig get config {
    switch (this) {
      case QuotePdfStyle.sade:
        return const QuotePdfThemeConfig(
          name: 'Sade',
          primaryColor: PdfColor.fromInt(0xFF007AFF),
          headerBgColor: PdfColor.fromInt(0xFFF8FAFC),
          headerTextColor: PdfColor.fromInt(0xFF0F172A),
          tableHeaderBg: PdfColor.fromInt(0xFFF1F5F9),
          tableHeaderTextColor: PdfColor.fromInt(0xFF1E293B),
          gridColor: PdfColor.fromInt(0xFFE2E8F0),
          gridLineWidth: 0.25,
          alternateRowColor: PdfColor.fromInt(0xFFFAFAFA),
          bodyFontSize: 8.4,
          smallFontSize: 7.3,
          headerFontSize: 8.5,
          cellPadding: 4.0,
          rowVerticalPadding: 3.0,
          pageMargin: 30.0,
          showCompanyBox: false,
          showSignatureBlock: true,
          showTaxDetails: true,
          compactRows: false,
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
  });
}
