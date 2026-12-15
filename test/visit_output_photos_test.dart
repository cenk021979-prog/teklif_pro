import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:teklif_pro/models/visit.dart';
import 'package:teklif_pro/screens/visits/widgets/visit_output_photo_dialog.dart';
import 'package:teklif_pro/services/service_photo_service.dart';
import 'package:teklif_pro/services/visit_document_service.dart';
import 'package:teklif_pro/services/visit_output_photos.dart';

class _Photos extends ServicePhotoService {
  final requests = <int>[];
  int? failedId;
  @override
  Future<List<ServicePhoto>> list(int visitId) async {
    expect(visitId, 7);
    return [
      for (final id in [1, 2, 3, 2, 4])
        ServicePhoto(
          id: id,
          visitId: id == 4 ? 99 : 7,
          clientUid: 'test$id',
          storedPath: '$id.png',
          contentType: 'image/png',
          sizeBytes: 70,
          source: id == 2 ? 'gallery' : 'camera',
          caption: 'Uzun açıklama ' * 25,
        ),
    ];
  }

  @override
  Future<Uint8List> content(int visitId, int photoId) async {
    expect(visitId, 7);
    requests.add(photoId);
    if (failedId == photoId) throw StateError('Geçici bağlantı sorunu');
    return base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('tr_TR'));
  test(
    'Only the current visit is included and the selection lives for one output',
    () async {
      final service = _Photos();
      final photos = VisitOutputPhotos(7, service);
      final all = await photos.prepare();
      expect(all.map((e) => e.number), [1, 2, 3]);
      photos.excluded = {2};
      final chosen = await photos.prepare();
      expect(chosen.map((e) => e.number), [1, 3]);
      photos.excluded = {1, 2, 3};
      expect(await photos.prepare(), isEmpty);
      expect(service.requests, [1, 2, 3]);
      expect((await VisitOutputPhotos(7, service).prepare()).length, 3);

      final visit = ServiceVisit.fromJson({
        'id': 7,
        'customer_id': 1,
        'status': 'completed',
        'scheduled_date': '2026-12-15T09:00:00',
        'created_at': '2026-12-15T09:00:00',
      });
      Future<int> pages(List<VisitOutputPhoto> selection) async {
        final pdf = await VisitDocumentService.buildVisitPdf(
          visit: visit,
          customer: null,
          user: null,
          photos: selection,
        );
        return RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(pdf)).length;
      }

      final initial = await pages([]);
      expect(initial, greaterThan(0));
      expect(await pages(chosen), initial + 1);
      expect(await pages(all), initial + 2);
    },
  );

  test('A missing photo requires retry or explicit exclusion', () async {
    final service = _Photos()..failedId = 2;
    final photos = VisitOutputPhotos(7, service);
    await expectLater(photos.prepare(), throwsStateError);
    photos.excluded = {2};
    expect((await photos.prepare()).length, 2);
    service.failedId = null;
    photos.excluded = {};
    expect((await photos.prepare()).length, 3);
    expect(service.requests, [1, 2, 3, 2]);
  });

  testWidgets(
    'Narrow photo dialog defaults to all and returns a private draft',
    (tester) async {
      tester.view.physicalSize = const Size(320, 580);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final photos = VisitOutputPhotos(7, _Photos());
      await photos.prepare();
      Set<int>? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                child: const Text('Fotoğraflar'),
                onPressed: () async {
                  result = await showDialog<Set<int>>(
                    context: context,
                    builder: (_) => VisitOutputPhotoDialog(photos: photos),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Fotoğraflar'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .map((e) => e.value),
        [true, true, true],
      );
      await tester.tap(find.byKey(const ValueKey('output_photo_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Uygula'));
      await tester.pumpAndSettle();
      expect(result, {1});
      expect(photos.excluded, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
