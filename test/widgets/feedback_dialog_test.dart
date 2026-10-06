import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/screens/widgets/feedback_dialog.dart';
import 'package:teklif_pro/services/system_service.dart';

/// Geri bildirim diyaloğu dar/kısa ekranda, klavye payında ve büyük yazıda
/// taşmadan açılır; alanlar ve Vazgeç/Kaydet kaydırma/dokunmayla erişilir.
/// Gerçek API çağrısı yok: yalnız sahte servis.
class _FakeSystemService extends SystemService {
  final calls = <(String, String)>[];
  Object? failWith;

  @override
  Future<void> feedback({
    required String screen,
    required String text,
    required String appVersion,
  }) async {
    calls.add((screen, text));
    if (failWith != null) throw failWith!;
  }
}

void main() {
  Future<_FakeSystemService> pumpOpen(
    WidgetTester tester, {
    double textScale = 1,
    double keyboard = 0,
  }) async {
    tester.view.physicalSize = const Size(320, 420);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final service = _FakeSystemService();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  showFeedbackDialog(context, screen: '/test', service: service),
              child: const Text('AÇ'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('AÇ'));
    await tester.pumpAndSettle();
    return service;
  }

  void expectActionsOnScreen(WidgetTester tester, double keyboard) {
    for (final finder in [
      find.widgetWithText(TextButton, 'Vazgeç'),
      find.byKey(const ValueKey('feedback_save')),
    ]) {
      final rect = tester.getRect(finder);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(420 - keyboard));
    }
  }

  testWidgets('320x420: taşma yok, alan kaydırılıp yazılır, Kaydet çalışır', (
    tester,
  ) async {
    final service = await pumpOpen(tester);
    expect(tester.takeException(), isNull);
    expectActionsOnScreen(tester, 0);
    await tester.ensureVisible(find.byKey(const ValueKey('feedback_text')));
    await tester.enterText(find.byKey(const ValueKey('feedback_text')), ' not ');
    await tester.tap(find.byKey(const ValueKey('feedback_save')));
    await tester.pumpAndSettle();
    expect(service.calls, [('/test', 'not')]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Not kaydedildi (yalnız bu bilgisayarda).'), findsOneWidget);
  });

  testWidgets('büyük yazı 1.6: taşma yok, Vazgeç ve Kaydet erişilir', (
    tester,
  ) async {
    final service = await pumpOpen(tester, textScale: 1.6);
    expect(tester.takeException(), isNull);
    expectActionsOnScreen(tester, 0);
    await tester.ensureVisible(find.byKey(const ValueKey('feedback_text')));
    await tester.enterText(find.byKey(const ValueKey('feedback_text')), 'x');
    await tester.tap(find.byKey(const ValueKey('feedback_save')));
    await tester.pumpAndSettle();
    expect(service.calls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('klavye payı 200dp: taşma yok, alan ve eylemler erişilir', (
    tester,
  ) async {
    final service = await pumpOpen(tester, keyboard: 200);
    expect(tester.takeException(), isNull);
    expectActionsOnScreen(tester, 200);
    await tester.ensureVisible(find.byKey(const ValueKey('feedback_text')));
    await tester.enterText(find.byKey(const ValueKey('feedback_text')), 'k');
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Vazgeç'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(service.calls, isEmpty);
  });

  testWidgets('boş not hata gösterir; servis hatasında diyalog açık kalır', (
    tester,
  ) async {
    final service = await pumpOpen(tester);
    await tester.tap(find.byKey(const ValueKey('feedback_save')));
    await tester.pumpAndSettle();
    expect(find.text('Kısa bir not yazın.'), findsOneWidget);
    expect(service.calls, isEmpty);
    expect(tester.takeException(), isNull);

    service.failWith = StateError('yazılamadı');
    await tester.enterText(find.byKey(const ValueKey('feedback_text')), 'a');
    await tester.tap(find.byKey(const ValueKey('feedback_save')));
    await tester.pumpAndSettle();
    expect(service.calls, hasLength(1));
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Kısa bir not yazın.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
