import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../core/storage.dart';
import 'service_photo_service.dart';

typedef VisitOutputPhoto = ({int number, Uint8List bytes});

/// Lives only as long as one preview. No write operations on the gallery.
class VisitOutputPhotos {
  VisitOutputPhotos(this.visitId, this.service);

  final int visitId;
  final ServicePhotoService service;
  final _session = Storage.getToken();
  final _bytes = <int, Uint8List>{};
  List<ServicePhoto>? _rows;
  Set<int> excluded = {};
  bool _disposed = false;

  List<ServicePhoto> get rows => _rows ?? const [];
  bool get listed => _rows != null;
  bool get valid => !_disposed && _session == Storage.getToken();
  Uint8List? thumbnail(int photoId) => _bytes[photoId];

  int get count => rows.where((p) => !excluded.contains(p.id)).length;

  void dispose() {
    _disposed = true;
    _bytes.clear();
  }

  void skipList() {
    _rows = const [];
  }

  Future<List<VisitOutputPhoto>> prepare() async {
    if (!valid) throw StateError('Servis formunu yeniden açın.');
    if (!listed) {
      final seen = <int>{};
      _rows = (await service.list(
        visitId,
      )).where((p) => p.visitId == visitId && seen.add(p.id)).toList();
    }
    final selected = <VisitOutputPhoto>[];
    for (final (index, photo) in rows.indexed) {
      if (!valid) throw StateError('Servis formunu yeniden açın.');
      if (excluded.contains(photo.id)) continue;
      if (!_bytes.containsKey(photo.id)) {
        try {
          final bytes = await service.content(visitId, photo.id);
          if (!valid) throw StateError('Servis formunu yeniden açın.');
          // Unsupported or corrupt files must be reported before export.
          pw.MemoryImage(bytes);
          _bytes[photo.id] = bytes;
        } catch (_) {
          continue;
        }
      }
      selected.add((number: index + 1, bytes: _bytes[photo.id]!));
    }
    if (!valid || selected.length != count) {
      throw StateError('Seçili fotoğrafların tümü yüklenemedi.');
    }
    return selected;
  }
}
