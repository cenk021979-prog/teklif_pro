import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/app_theme.dart';
import '../../core/browser_file_download.dart';
import '../../core/storage.dart';
import '../../models/customer.dart';
import '../../models/quote.dart';
import '../../models/user.dart';
import '../../services/pdf/quote_pdf_style.dart';
import '../../services/quote_document_service.dart';
import 'quote_ui_actions.dart';
import 'widgets/quote_pdf_web_viewer.dart';

class QuotePdfPreviewScreen extends StatefulWidget {
  final Quote quote;
  final Customer? customer;
  final User? user;
  final QuotePdfStyle? initialStyle;

  const QuotePdfPreviewScreen({
    super.key,
    required this.quote,
    required this.customer,
    required this.user,
    this.initialStyle,
  });

  @override
  State<QuotePdfPreviewScreen> createState() => _QuotePdfPreviewScreenState();
}

class _QuotePdfPreviewScreenState extends State<QuotePdfPreviewScreen> {
  late QuotePdfStyle _selectedStyle;
  late Future<Uint8List> _pdfFuture;

  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    _selectedStyle = widget.initialStyle ??
        QuotePdfStyle.fromString(Storage.getQuotePdfStyle());
    _loadPdf();
  }

  void _loadPdf() {
    _pdfFuture = QuoteDocumentService.buildQuotePdf(
      quote: widget.quote,
      customer: widget.customer,
      user: widget.user,
      style: _selectedStyle,
    );
  }

  void _onStyleChanged(QuotePdfStyle newStyle) {
    if (_selectedStyle == newStyle) return;
    setState(() {
      _selectedStyle = newStyle;
      _loadPdf();
    });
    Storage.saveQuotePdfStyle(newStyle.name);
  }

  String get _fileName {
    final code = (widget.quote.quoteCode ?? 'teklif-${widget.quote.id}').trim();
    final safeCode = code.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-');
    return 'Teklif_$safeCode.pdf';
  }

  Future<void> _downloadPdf() async {
    if (_downloading) {
      return;
    }

    setState(() => _downloading = true);
    try {
      final bytes = await _pdfFuture;
      final downloaded = await downloadPdfFile(bytes, _fileName);
      if (!downloaded) {
        await Printing.sharePdf(bytes: bytes, filename: _fileName);
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teklif PDF indirilemedi')),
      );
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  Future<void> _sendByEmail() async {
    await QuoteUiActions.showSendEmailDialog(
      context,
      quote: widget.quote,
      customer: widget.customer,
    );
  }

  Widget _buildErrorState(Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppTheme.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.picture_as_pdf_outlined,
                color: AppTheme.danger,
                size: 34,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Teklif PDF onizlemesi acilamadi',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.textDark,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              error.toString(),
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: AppTheme.textMedium,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionBar() {
    final actionStyle = FilledButton.styleFrom(
      minimumSize: const Size(0, 42),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'PDF Stili:',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SegmentedButton<QuotePdfStyle>(
                    segments: const [
                      ButtonSegment(
                        value: QuotePdfStyle.sade,
                        label: Text('Sade'),
                      ),
                      ButtonSegment(
                        value: QuotePdfStyle.kurumsal,
                        label: Text('Kurumsal'),
                      ),
                      ButtonSegment(
                        value: QuotePdfStyle.teknik,
                        label: Text('Teknik'),
                      ),
                    ],
                    selected: {_selectedStyle},
                    onSelectionChanged: (newSelection) {
                      if (newSelection.isNotEmpty) {
                        _onStyleChanged(newSelection.first);
                      }
                    },
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _downloading ? null : _downloadPdf,
                    icon: _downloading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: const Text('İndir'),
                    style: actionStyle,
                  ),
                  FilledButton.icon(
                    onPressed: _downloading ? null : _sendByEmail,
                    icon: const Icon(Icons.email_outlined, size: 18),
                    label: const Text('Firmaya Mail Gönder'),
                    style: actionStyle,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPreviewBody() {
    if (supportsQuotePdfWebViewer) {
      return FutureBuilder<Uint8List>(
        key: ValueKey(_selectedStyle),
        future: _pdfFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildErrorState(snapshot.error!);
          }
          final bytes = snapshot.data;
          if (bytes == null || bytes.isEmpty) {
            return _buildErrorState('PDF verisi oluşturulamadı');
          }
          return QuotePdfWebViewer(
            key: ValueKey(_selectedStyle),
            bytes: bytes,
            fileName: _fileName,
          );
        },
      );
    }

    return PdfPreview(
      key: ValueKey(_selectedStyle),
      build: (_) => _pdfFuture,
      pdfFileName: _fileName,
      allowPrinting: false,
      allowSharing: false,
      useActions: false,
      canChangeOrientation: false,
      canChangePageFormat: false,
      canDebug: false,
      maxPageWidth: 900,
      loadingWidget: const Center(child: CircularProgressIndicator()),
      onError: (context, error) => _buildErrorState(error),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.quote.quoteCode ?? 'Teklif PDF')),
      body: Column(
        children: [
          _buildActionBar(),
          const Divider(height: 1),
          Expanded(child: _buildPreviewBody()),
        ],
      ),
    );
  }
}
