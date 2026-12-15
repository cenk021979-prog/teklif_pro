import 'package:flutter/material.dart';

import '../../../services/visit_output_photos.dart';

class VisitOutputPhotoDialog extends StatefulWidget {
  const VisitOutputPhotoDialog({super.key, required this.photos});

  final VisitOutputPhotos photos;

  @override
  State<VisitOutputPhotoDialog> createState() => _VisitOutputPhotoDialogState();
}

class _VisitOutputPhotoDialogState extends State<VisitOutputPhotoDialog> {
  late final _excluded = Set<int>.of(widget.photos.excluded);

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final retry = photos.rows.any(
      (p) => !_excluded.contains(p.id) && photos.thumbnail(p.id) == null,
    );
    return AlertDialog(
      insetPadding: const EdgeInsets.all(12),
      scrollable: true,
      title: Text(
        'Servis fotoğrafları (${photos.rows.length - _excluded.length}/${photos.rows.length})',
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'İşaretini kaldırdığınız fotoğraflar yalnızca bu çıktıdan çıkar. Servis kaydında kalır.',
            ),
            for (final (index, photo) in photos.rows.indexed)
              CheckboxListTile(
                key: ValueKey('output_photo_${photo.id}'),
                contentPadding: EdgeInsets.zero,
                value: !_excluded.contains(photo.id),
                onChanged: (checked) => setState(() {
                  if (checked == true) {
                    _excluded.remove(photo.id);
                  } else {
                    _excluded.add(photo.id);
                  }
                }),
                title: Text('Fotoğraf ${index + 1}'),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (photos.thumbnail(photo.id) case final bytes?)
                      Image.memory(
                        bytes,
                        height: 96,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Text('Yüklenemedi'),
                      )
                    else
                      const Text('Yüklenemedi'),
                    if (photo.caption?.trim().isNotEmpty == true)
                      Text(
                        photo.caption!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _excluded),
          child: Text(retry ? 'Tekrar dene' : 'Uygula'),
        ),
      ],
    );
  }
}
