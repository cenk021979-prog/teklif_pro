import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/app_theme.dart';
import '../../core/browser_file_download.dart';
import '../../models/customer.dart';
import '../../models/user.dart';
import '../../models/visit.dart';
import '../../services/service_photo_service.dart';
import '../../services/visit_document_service.dart';
import '../../services/visit_output_photos.dart';
import '../quotes/widgets/quote_pdf_web_viewer.dart';
import 'visit_ui_actions.dart';
import 'widgets/visit_output_photo_dialog.dart';

class VisitPdfPreviewScreen extends StatefulWidget {
  final ServiceVisit visit;
  final Customer? customer;
  final User? user;
  final ServicePhotoService? photoService;

  const VisitPdfPreviewScreen({
    super.key,
    required this.visit,
    required this.customer,
    required this.user,
    this.photoService,
  });

  @override
  State<VisitPdfPreviewScreen> createState() => _VisitPdfPreviewScreenState();
}

class _VisitPdfPreviewScreenState extends State<VisitPdfPreviewScreen> {
  late Future<Uint8List> _pdfFuture;
  late final _photos = VisitOutputPhotos(
    widget.visit.id,
    widget.photoService ?? ServicePhotoService(),
  );
  bool _loading = true;
  String? _photoError;

  bool _downloading = false;
  bool _choosing = false;

  @override
  void initState() {
    super.initState();
    _pdfFuture = _generate();
  }

  @override
  void dispose() {
    _photos.dispose();
    super.dispose();
  }

  Future<Uint8List> _generate() async {
    _loading = true;
    _photoError = null;
    var photosReady = false;
    try {
      final photos = await _photos.prepare();
      photosReady = true;
      return await VisitDocumentService.buildVisitPdf(
        visit: widget.visit,
        customer: widget.customer,
        user: widget.user,
        photos: photos,
      );
    } catch (_) {
      _photoError = !_photos.valid
          ? 'Oturum değişti. Servis formunu yeniden açın.'
          : photosReady
          ? 'Servis PDF oluşturulamadı.'
          : !_photos.listed
          ? 'Fotoğraflar alınamadı. Yeniden deneyin veya fotoğrafsız devam edin.'
          : 'Bazı fotoğraflar yüklenemedi. Fotoğraflar bölümünden tekrar deneyin veya bu fotoğrafların işaretini kaldırın.';
      return Uint8List(0);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _refreshPdf() {
    setState(() => _pdfFuture = _generate());
  }

  Future<void> _choosePhotos() async {
    setState(() => _choosing = true);
    final result = await showDialog<Set<int>>(
      context: context,
      builder: (_) => VisitOutputPhotoDialog(photos: _photos),
    );
    if (!mounted) return;
    setState(() => _choosing = false);
    if (result == null) return;
    _photos.excluded = result;
    _refreshPdf();
  }

  Future<void> _printPdf() async {
    setState(() => _downloading = true);
    try {
      final bytes = await _pdfFuture;
      if (!mounted || !_photos.valid || bytes.isEmpty) return;
      await Printing.layoutPdf(name: _fileName, onLayout: (_) async => bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Servis PDF yazdırılamadı')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  String get _fileName {
    final code = (widget.visit.serviceCode ?? 'servis-${widget.visit.id}')
        .trim();
    final safeCode = code.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-');
    return '$safeCode.pdf';
  }

  Future<void> _downloadPdf() async {
    if (_downloading) {
      return;
    }

    setState(() => _downloading = true);
    try {
      final bytes = await _pdfFuture;
      if (!mounted || !_photos.valid || bytes.isEmpty) return;
      final downloaded = await downloadPdfFile(bytes, _fileName);
      if (!downloaded) {
        await Printing.sharePdf(bytes: bytes, filename: _fileName);
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Servis PDF indirilemedi')));
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  Future<void> _sendByEmail() async {
    await VisitUiActions.showSendEmailDialog(
      context,
      visit: widget.visit,
      customer: widget.customer,
    );
  }

  Widget _buildErrorState(Object error) {
    return Center(
      child: SingleChildScrollView(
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
              'Servis PDF önizlemesi açılamadı',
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
    final blocked =
        _downloading || _loading || _photoError != null || !_photos.valid;
    final actionStyle = FilledButton.styleFrom(
      minimumSize: const Size(0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      color: Colors.white,
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          if (_loading || _photos.rows.isNotEmpty)
            FilledButton.tonalIcon(
              onPressed: _downloading || _loading || !_photos.valid
                  ? null
                  : _choosePhotos,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(
                _loading
                    ? 'Fotoğraflar yükleniyor…'
                    : 'Fotoğraflar (${_photos.count}/${_photos.rows.length})',
                overflow: TextOverflow.ellipsis,
              ),
              style: actionStyle,
            ),
          if (!_loading && !_photos.listed && _photos.valid) ...[
            TextButton(
              onPressed: _refreshPdf,
              child: const Text('Tekrar dene'),
            ),
            TextButton(
              onPressed: () {
                _photos.skipList();
                _refreshPdf();
              },
              child: const Text('Fotoğrafsız devam et'),
            ),
          ],
          FilledButton.tonalIcon(
            onPressed: blocked ? null : _downloadPdf,
            icon: _downloading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_rounded),
            label: const Text('İndir'),
            style: actionStyle,
          ),
          FilledButton.tonalIcon(
            onPressed: blocked ? null : _printPdf,
            icon: const Icon(Icons.print_outlined),
            label: const Text('Yazdır'),
            style: actionStyle,
          ),
          FilledButton.icon(
            onPressed: _downloading ? null : _sendByEmail,
            icon: const Icon(Icons.email_outlined),
            label: const Text('Firmaya Mail Gonder'),
            style: actionStyle,
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewBody() {
    if (_choosing && supportsQuotePdfWebViewer) return const SizedBox.shrink();
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_photoError != null) return _buildErrorState(_photoError!);
    if (supportsQuotePdfWebViewer) {
      return FutureBuilder<Uint8List>(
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
            return _buildErrorState('PDF verisi olusturulamadi');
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
      appBar: AppBar(title: Text(widget.visit.serviceCode ?? 'Servis PDF')),
      body: Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .42,
            ),
            child: SingleChildScrollView(child: _buildActionBar()),
          ),
          const Divider(height: 1),
          Expanded(child: _buildPreviewBody()),
        ],
      ),
    );
  }
}
