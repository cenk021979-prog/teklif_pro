import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/screens/visits/widgets/service_photo_gallery.dart';
import 'package:teklif_pro/services/service_photo_service.dart';

/// TP-022: servis detayında kayıtlı fotoğraflar; yoksa bölüm görünmez,
/// liste alınamazsa sessizce boş değil açık bir not gösterilir.
void main() {
  Future<void> pump(WidgetTester tester, _FakeService service) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ServicePhotoGallery(visitId: 5, service: service),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('fotoğraf yoksa bölüm gösterilmez', (tester) async {
    await pump(tester, _FakeService([]));
    expect(find.byKey(const ValueKey('visit_detail_photos')), findsNothing);
    expect(find.textContaining('Servis Fotoğrafları'), findsNothing);
  });

  testWidgets('kayıtlı fotoğraflar sayı ve açıklamayla listelenir', (
    tester,
  ) async {
    final service = _FakeService([_photo(1, 'Pano önce'), _photo(2, null)]);
    await pump(tester, service);
    expect(find.text('Servis Fotoğrafları (2)'), findsOneWidget);
    expect(find.text('Pano önce'), findsOneWidget);
    expect(service.downloaded, [1, 2]);
  });

  testWidgets('liste alınamazsa açık hata notu görünür', (tester) async {
    await pump(tester, _FakeService([], fail: true));
    expect(
      find.byKey(const ValueKey('visit_detail_photos_error')),
      findsOneWidget,
    );
  });
}

ServicePhoto _photo(int id, String? caption) => ServicePhoto(
  id: id,
  visitId: 5,
  clientUid: 'uid-$id-0000000',
  storedPath: '2026-10/SRV_0$id.jpg',
  contentType: 'image/jpeg',
  sizeBytes: 4,
  caption: caption,
);

class _FakeService extends ServicePhotoService {
  final List<ServicePhoto> photos;
  final bool fail;
  final downloaded = <int>[];

  _FakeService(this.photos, {this.fail = false});

  @override
  Future<List<ServicePhoto>> list(int visitId) async {
    if (fail) throw StateError('bağlantı yok');
    return photos;
  }

  @override
  Future<Uint8List> content(int visitId, int photoId) async {
    downloaded.add(photoId);
    return Uint8List.fromList([0xff, 0xd8, 0xff, photoId]);
  }
}
