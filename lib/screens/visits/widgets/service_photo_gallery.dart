import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../services/service_photo_service.dart';
import '../../widgets/app_shell.dart';

/// Servis detayında kayıtlı fotoğraflar. Görseller oturum başlığıyla
/// indirilir; fotoğraf yoksa bölüm gösterilmez.
class ServicePhotoGallery extends StatefulWidget {
  final int visitId;
  final ServicePhotoService? service;

  const ServicePhotoGallery({super.key, required this.visitId, this.service});

  @override
  State<ServicePhotoGallery> createState() => _ServicePhotoGalleryState();
}

class _ServicePhotoGalleryState extends State<ServicePhotoGallery> {
  late final ServicePhotoService _service =
      widget.service ?? ServicePhotoService();
  List<ServicePhoto> _photos = const [];
  final Map<int, Uint8List> _bytes = {};
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final photos = await _service.list(widget.visitId);
      if (!mounted) return;
      setState(() => _photos = photos);
      for (final photo in photos) {
        _service
            .content(widget.visitId, photo.id)
            .then((bytes) {
              if (mounted) setState(() => _bytes[photo.id] = bytes);
            })
            .catchError((Object _) {});
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _open(ServicePhoto photo) {
    final bytes = _bytes[photo.id];
    if (bytes == null) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: InteractiveViewer(
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            if ((photo.caption ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(photo.caption!),
              ),
            if (ServicePhoto.sourceLabel(photo.source) != null)
              Text(ServicePhoto.sourceLabel(photo.source)!),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Kapat'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Padding(
        padding: EdgeInsets.only(top: 20),
        child: Text(
          'Servis fotoğrafları yüklenemedi.',
          key: ValueKey('visit_detail_photos_error'),
          style: TextStyle(color: AppTheme.textMedium),
        ),
      );
    }
    if (_photos.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: AppSectionCard(
        key: const ValueKey('visit_detail_photos'),
        icon: Icons.photo_library_outlined,
        title: 'Servis Fotoğrafları (${_photos.length})',
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final photo in _photos)
                SizedBox(
                  width: 120,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () => _open(photo),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 120,
                            height: 90,
                            child: _bytes[photo.id] == null
                                ? const ColoredBox(
                                    color: Color(0x11000000),
                                    child: Icon(Icons.image_outlined),
                                  )
                                : Image.memory(
                                    _bytes[photo.id]!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.broken_image_outlined),
                                  ),
                          ),
                        ),
                      ),
                      if ((photo.caption ?? '').isNotEmpty)
                        Text(
                          photo.caption!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      if (ServicePhoto.sourceLabel(photo.source) != null)
                        Text(
                          ServicePhoto.sourceLabel(photo.source)!,
                          key: ValueKey('service_photo_source_${photo.id}'),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMedium,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
