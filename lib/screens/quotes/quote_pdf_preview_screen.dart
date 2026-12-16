import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/app_theme.dart';
import '../../core/browser_file_download.dart';
import '../../core/storage.dart';
import '../../models/customer.dart';
import '../../models/quote.dart';
import '../../models/project_document.dart';
import '../../services/pdf/quote_document_kind.dart';
import '../../models/user.dart';
import '../../services/pdf/quote_pdf_style.dart';
import '../../services/quote_document_service.dart';
import '../../services/quote_product_images.dart';
import 'widgets/quote_pdf_web_viewer.dart';
import 'widgets/quote_product_image_dialog.dart';

class QuotePdfPreviewScreen extends StatefulWidget {
  final Quote? quote;
  final ProjectDocument? projectDocument;
  final Customer? customer;
  final User? user;
  final QuotePdfStyle? initialStyle;

  const QuotePdfPreviewScreen({
    super.key,
    required this.quote,
    required this.customer,
    required this.user,
    this.initialStyle,
  }) : projectDocument = null;

  const QuotePdfPreviewScreen.project({
    super.key,
    required ProjectDocument document,
    required this.user,
    this.initialStyle,
  }) : projectDocument = document,
       quote = null,
       customer = null;

  @override
  State<QuotePdfPreviewScreen> createState() => _QuotePdfPreviewScreenState();
}

class _QuotePdfPreviewScreenState extends State<QuotePdfPreviewScreen> {
  late QuotePdfStyle _selectedStyle;
  late Future<Uint8List> _pdfFuture;

  bool _downloading = false;
  bool _choosing = false;
  late final Future<Map<int, Uint8List>> _images;
  Map<int, Uint8List> _available = const {};
  Set<int> _selectedRows = const {};
  QuoteDocumentKind _kind = QuoteDocumentKind.offer;

  @override
  void initState() {
    super.initState();
    if (widget.quote case final quote?) {
      _images = loadQuoteProductImages(quote).then((images) {
        if (mounted && images.isNotEmpty) {
          setState(() {
            _available = images;
            _selectedRows = {
              for (final row in images.keys)
                if (row >= 0 &&
                    row < quote.items.length &&
                    quote.items[row].showImage)
                  row,
            };
          });
        }
        return images;
      });
    }
    _selectedStyle =
        widget.initialStyle ??
        QuotePdfStyle.fromString(Storage.getQuotePdfStyle());
    _loadPdf();
  }

  void _loadPdf() {
    final project = widget.projectDocument;
    if (project != null) {
      _pdfFuture = QuoteDocumentService.buildProjectPdf(
        snapshot: project,
        user: widget.user,
        style: _selectedStyle,
        kind: _kind,
      );
      return;
    }
    final current = widget;
    final style = _selectedStyle;
    final kind = _kind;
    _pdfFuture = _images.then(
      (images) => QuoteDocumentService.buildQuotePdf(
        quote: current.quote!,
        customer: current.customer,
        user: current.user,
        style: style,
        kind: kind,
        productImages: {
          for (final i in _selectedRows)
            if (images[i] != null) i: images[i]!,
        },
      ),
    );
  }

  Future<void> _chooseImages() async {
    setState(() => _choosing = true);
    final rows = await chooseQuoteProductImages(
      context,
      widget.quote!,
      _available,
      _selectedRows,
    );
    if (!mounted) return;
    setState(() {
      _choosing = false;
      if (rows != null) {
        _selectedRows = rows;
        _loadPdf();
      }
    });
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
    final code =
        (widget.projectDocument == null
                ? (widget.quote!.quoteCode ?? 'teklif-${widget.quote!.id}')
                : 'Proje-${widget.projectDocument!.project.id}')
            .trim();
    final safeCode = code.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-');
    return '${_kind.filePrefix}_$safeCode.pdf';
  }

  Future<void> _downloadPdf() async {
    if (_downloading) {
      return;
    }

    setState(() => _downloading = true);
    try {
      final fileName = _fileName;
      final bytes = await _pdfFuture;
      final downloaded = await downloadPdfFile(bytes, fileName);
      if (!downloaded) {
        await Printing.sharePdf(bytes: bytes, filename: fileName);
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PDF indirilemedi')));
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  Future<void> _printPdf() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final name = _fileName;
      final bytes = await _pdfFuture;
      if (!mounted) return;
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('PDF yazdırılamadı')));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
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
              'PDF önizlemesi açılamadı',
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
              DropdownButton<QuoteDocumentKind>(
                value: _kind,
                key: const ValueKey('document-kind'),
                items: QuoteDocumentKind.values
                    .map(
                      (k) => DropdownMenuItem(value: k, child: Text(k.label)),
                    )
                    .toList(),
                onChanged: _downloading
                    ? null
                    : (kind) {
                        if (kind == null || kind == _kind) return;
                        setState(() {
                          _kind = kind;
                          _loadPdf();
                        });
                      },
              ),
              DropdownButton<QuotePdfStyle>(
                value: _selectedStyle,
                key: const ValueKey('pdf-style'),
                items: QuotePdfStyle.values
                    .map(
                      (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                    )
                    .toList(),
                onChanged: _downloading
                    ? null
                    : (style) {
                        if (style != null) _onStyleChanged(style);
                      },
              ),
              if (_available.isNotEmpty)
                TextButton(
                  onPressed: _downloading ? null : _chooseImages,
                  child: Text(
                    'Ürün görselleri (${_selectedRows.length}/${_available.length})',
                  ),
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
                  FilledButton.tonalIcon(
                    onPressed: _downloading ? null : _printPdf,
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: const Text('Yazdır'),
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
    if (_choosing && supportsQuotePdfWebViewer) return const SizedBox.shrink();
    if (supportsQuotePdfWebViewer) {
      return FutureBuilder<Uint8List>(
        key: ObjectKey(_pdfFuture),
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
            key: ObjectKey(_pdfFuture),
            bytes: bytes,
            fileName: _fileName,
          );
        },
      );
    }

    return PdfPreview(
      key: ObjectKey(_pdfFuture),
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
      appBar: AppBar(
        title: Text(
          '${_kind.label} • ${widget.projectDocument?.project.title ?? widget.quote!.quoteCode ?? widget.quote!.title}',
        ),
      ),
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
