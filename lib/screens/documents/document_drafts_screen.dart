import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../services/document_draft_service.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import 'widgets/document_picker.dart';

/// TP-023: fiş/fatura belgesi yükle → düzenlenebilir taslak.
class DocumentDraftsScreen extends StatefulWidget {
  final DocumentPicker? picker;
  final DocumentDraftService? service;

  const DocumentDraftsScreen({super.key, this.picker, this.service});

  @override
  State<DocumentDraftsScreen> createState() => _DocumentDraftsScreenState();
}

class _DocumentDraftsScreenState extends State<DocumentDraftsScreen> {
  late final DocumentPicker _picker = widget.picker ?? PlatformDocumentPicker();
  late final DocumentDraftService _service =
      widget.service ?? DocumentDraftService();
  List<DraftSummary> _drafts = const [];
  bool _loading = true;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final drafts = await _service.list();
      if (mounted) setState(() => _drafts = drafts);
    } catch (error) {
      if (mounted) setState(() => _error = parseApiError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pick(DocumentSource source) async {
    final PickedDocument? picked;
    try {
      picked = await _picker.pick(source);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          buildErrorSnackBar(
            source == DocumentSource.camera
                ? 'Kamera açılamadı (izin verilmemiş olabilir)'
                : 'Dosya seçilemedi',
          ),
        );
      }
      return;
    }
    if (picked == null || !mounted) return;
    setState(() => _uploading = true);
    // Aynı kimlikle tekrar gönderim mükerrer taslak açmaz.
    final uid = DocumentDraftService.newClientUid();
    try {
      final draft = await _service.upload(
        clientUid: uid,
        bytes: picked.bytes,
        fileName: picked.name,
      );
      if (!mounted) return;
      await context.push('/documents/${draft.id}');
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          buildErrorSnackBar('Belge yüklenemedi: ${parseApiError(error)}'),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('dd.MM.yyyy HH:mm');
    return Scaffold(
      appBar: AppOperationAppBar(
        title: 'Belgeden Fatura Taslağı',
        parentTitle: 'Muhasebe',
        parentRoute: '/accounting',
        actions: [
          IconButton(
            key: const ValueKey('documents_rules'),
            tooltip: 'Düzeltme Kitaplığı',
            onPressed: () => context.push('/documents/rules'),
            icon: const Icon(Icons.rule),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: AppScrollableBody(
          maxWidth: 760,
          children: [
            AppSectionCard(
              icon: Icons.document_scanner_outlined,
              title: 'Fiş / Fatura Yükle',
              description:
                  'Fotoğraf, PDF veya e-Fatura XML yükleyin. Okunan bilgiler '
                  'düzenlenebilir taslak olarak gelir; muhasebeye ve stoğa '
                  'yalnız siz onaylayınca işlenir. Belge yalnız bu sunucuda '
                  'işlenir; içindeki yazılar komut olarak değerlendirilmez.',
              children: [
                if (_uploading)
                  const Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 10),
                      Text('Belge yükleniyor ve okunuyor…'),
                    ],
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_picker.supportsCamera)
                        FilledButton.icon(
                          key: const ValueKey('documents_camera'),
                          onPressed: () => _pick(DocumentSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: const Text('Fotoğraf Çek'),
                        ),
                      OutlinedButton.icon(
                        key: const ValueKey('documents_gallery'),
                        onPressed: () => _pick(DocumentSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Galeriden'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('documents_file'),
                        onPressed: () => _pick(DocumentSource.file),
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('PDF / XML Seç'),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_error != null)
              Column(
                children: [
                  Text(_error!, style: const TextStyle(color: AppTheme.danger)),
                  TextButton(
                    onPressed: _load,
                    child: const Text('Tekrar Dene'),
                  ),
                ],
              )
            else if (_drafts.isEmpty)
              const Text(
                'Henüz belge taslağı yok.',
                style: TextStyle(color: AppTheme.textMedium),
              )
            else
              for (final draft in _drafts)
                Card(
                  child: ListTile(
                    key: ValueKey('document_draft_${draft.id}'),
                    leading: Icon(switch (draft.sourceKind) {
                      'ubl_xml' => Icons.code,
                      'image' => Icons.image_outlined,
                      _ => Icons.picture_as_pdf_outlined,
                    }),
                    title: Text(
                      [
                        draft.supplierName ?? draft.originalName ?? 'Belge',
                        if (draft.invoiceNumber != null) draft.invoiceNumber!,
                      ].join(' · '),
                    ),
                    subtitle: Text(
                      [
                        DocumentDraft.statusLabels[draft.status] ??
                            draft.status,
                        if (draft.grandTotal != null)
                          '${draft.grandTotal} ${draft.currency ?? ''}'.trim(),
                        if (draft.status == 'draft' && draft.flagCount > 0)
                          '${draft.flagCount} alan kontrol bekliyor',
                        date.format(draft.createdAt.toLocal()),
                      ].join(' · '),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await context.push('/documents/${draft.id}');
                      if (mounted) await _load();
                    },
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
