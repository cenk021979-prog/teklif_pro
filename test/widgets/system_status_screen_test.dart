import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/build_info.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/screens/system/system_status_screen.dart';
import 'package:teklif_pro/screens/widgets/feedback_dialog.dart';
import 'package:teklif_pro/services/system_service.dart';

Map<String, dynamic> _status({
  bool enabled = false,
  Map<String, dynamic>? lastError,
}) => {
  'backend': {'running': true},
  'build': null,
  'git': {'head': 'abc', 'dirty': true},
  'database': {
    'path': r'E:\teklif_pro\backend\dev_teklif_pro.db',
    'exists': true,
    'size': 876544,
    'integrity': 'ok',
    'alembic': '0014_service_final_total',
  },
  'local_backup': {
    'root': r'E:\teklif_pro\backups\auto',
    'last_success_at': '2026-09-30T02:43:35',
    'last_file':
        r'E:\teklif_pro\backups\auto\daily\teklif_pro_2026-09-30.db.gz',
    'policy': '7 günlük · 5 haftalık · 12 aylık · 5 manuel',
  },
  'external_backup': {
    'enabled': enabled,
    'path': enabled ? r'D:\USB' : null,
    'root': enabled ? r'D:\USB\TeklifPro_Backup' : null,
    'last_success_at': null,
    'last_snapshot': null,
    'last_error': lastError,
    'policy': '5 haftalık · 12 aylık',
  },
  'logs_dir': r'E:\teklif_pro\logs',
  'restore_doc': r'E:\teklif_pro\docs\operations\backup_and_restore.md',
};

class _FakeSystem extends SystemService {
  Map<String, dynamic> current;
  Map<String, dynamic> nextBackup;
  final setCalls = <(bool, String?)>[];
  final feedbackCalls = <(String, String)>[];

  _FakeSystem(this.current, {Map<String, dynamic>? nextBackup})
    : nextBackup = nextBackup ?? const {};

  @override
  Future<Map<String, dynamic>> status() async => current;

  @override
  Future<Map<String, dynamic>> backupNow() async => nextBackup;

  @override
  Future<Map<String, dynamic>> testExternal(String path) async => {
    'ok': true,
    'root': '$path\\TeklifPro_Backup',
    'free_bytes': 5368709120,
  };

  @override
  Future<Map<String, dynamic>> setExternal({
    required bool enabled,
    String? path,
  }) async {
    setCalls.add((enabled, path));
    current = _status(enabled: enabled);
    return current;
  }

  @override
  Future<void> feedback({
    required String screen,
    required String text,
    required String appVersion,
  }) async => feedbackCalls.add((screen, text));
}

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  Future<void> pump(WidgetTester tester, SystemService service) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: MaterialApp(home: SystemStatusScreen(service: service)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sürüm, veritabanı, yedek durumu ve geri yükleme yolu görünür', (
    tester,
  ) async {
    await pump(tester, _FakeSystem(_status()));
    expect(find.text(BuildInfo.label), findsOneWidget);
    expect(
      find.text(r'E:\teklif_pro\backend\dev_teklif_pro.db'),
      findsOneWidget,
    );
    expect(find.textContaining('sağlam'), findsOneWidget);
    expect(find.text('30.09.2026 02:43'), findsOneWidget);
    expect(find.text('teklif_pro_2026-09-30.db.gz'), findsOneWidget);
    expect(find.text('Kapalı'), findsOneWidget);
    // Tek tıkla geri yükleme yok; belgelenmiş yol gösterilir.
    expect(
      find.ancestor(
        of: find.textContaining('Geri Yükle'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
      findsNothing,
    );
    expect(find.textContaining('backup_and_restore.md'), findsOneWidget);
  });

  testWidgets('harici hata varken "başarılı" denmez, hata açıkça görünür', (
    tester,
  ) async {
    const failure =
        'Harici yedek alınamadı. Yerel yedek başarıyla oluşturuldu. Neden: Harici yedek klasörüne ulaşılamıyor: D:\\USB';
    final service = _FakeSystem(
      _status(enabled: true),
      nextBackup: {
        'local': {
          'file': r'E:\backups\manual\teklif_pro_manual_20260930_230000.db.gz',
          'integrity': 'ok',
        },
        'external': {'state': 'failed', 'error': failure},
        'status': _status(
          enabled: true,
          lastError: {'at': '2026-09-30T23:00:00', 'message': failure},
        ),
      },
    );
    await pump(tester, service);
    await tester.tap(find.byKey(const ValueKey('system_backup_now')));
    await tester.pumpAndSettle();
    expect(find.text(failure), findsNWidgets(2)); // mesaj + kalıcı hata satırı
    expect(find.byKey(const ValueKey('system_external_error')), findsOneWidget);
    expect(find.textContaining('Yerel ve harici yedek alındı'), findsNothing);
  });

  testWidgets('harici yedek: test et ve aç', (tester) async {
    final service = _FakeSystem(_status());
    await pump(tester, service);
    await tester.tap(find.byKey(const ValueKey('system_external_test')));
    await tester.pumpAndSettle();
    expect(find.text('Önce bir klasör seçin.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('system_external_path')),
      r'D:\USB',
    );
    await tester.tap(find.byKey(const ValueKey('system_external_test')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Yazma testi başarılı'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('system_external_switch')));
    await tester.pumpAndSettle();
    expect(service.setCalls.single, (true, r'D:\USB'));
    expect(find.text('Açık'), findsOneWidget);
  });

  testWidgets('geri bildirim notu ekran bilgisiyle yerel kaydedilir', (
    tester,
  ) async {
    final service = _FakeSystem(_status());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showFeedbackDialog(
                context,
                screen: '/quotes/new',
                service: service,
              ),
              child: const Text('AC'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('AC'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('feedback_save')));
    await tester.pumpAndSettle();
    expect(find.text('Kısa bir not yazın.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('feedback_text')),
      'Ürün aramada duraksadım',
    );
    await tester.tap(find.byKey(const ValueKey('feedback_save')));
    await tester.pumpAndSettle();
    expect(service.feedbackCalls.single, (
      '/quotes/new',
      'Ürün aramada duraksadım',
    ));
    expect(find.textContaining('yalnız bu bilgisayarda'), findsOneWidget);
  });
}
