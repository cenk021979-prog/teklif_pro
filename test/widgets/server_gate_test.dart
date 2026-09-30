import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/internet_guard.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/providers/auth_provider.dart';

class _FakeServer extends InternetHealthService {
  bool up;
  int calls = 0;
  _FakeServer(this.up, {bool local = true}) : super(localServer: local);

  @override
  Future<bool> isServerUp() async {
    calls++;
    return up;
  }
}

/// TP-019L: yerel üründe kilit ekranı internet değil sunucu durumunu söyler.
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
  });

  Future<void> pump(WidgetTester tester, _FakeServer server) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: MaterialApp(
          home: AppInternetGate(
            service: server,
            child: const Scaffold(body: Text('UYGULAMA')),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('sunucu kapalı: yanıltıcı internet mesajı yok, kayıt yolu var', (
    tester,
  ) async {
    await pump(tester, _FakeServer(false));
    expect(find.text('Sunucuya ulaşılamıyor'), findsOneWidget);
    expect(find.textContaining('İnternet bağlantısı gerekli'), findsNothing);
    expect(find.textContaining(r'logs\backend.err.log'), findsOneWidget);
    expect(find.text('Ayarları Aç'), findsNothing);
    expect(find.text('UYGULAMA'), findsNothing);
  });

  testWidgets('merkezi sunucu: TeklifPro.bat/yerel kayıt yolu önerilmez', (
    tester,
  ) async {
    await pump(tester, _FakeServer(false, local: false));
    expect(find.text('Sunucuya ulaşılamıyor'), findsOneWidget);
    expect(find.textContaining('İnternet bağlantınızı kontrol'), findsOneWidget);
    expect(find.textContaining('TeklifPro.bat'), findsNothing);
    expect(find.textContaining(r'logs\backend.err.log'), findsNothing);
    expect(find.text('UYGULAMA'), findsNothing);
  });

  test('yerel/merkezi adres ayrımı', () {
    expect(InternetHealthService.isLocalUrl('http://127.0.0.1:8055/api/v1'), isTrue);
    expect(InternetHealthService.isLocalUrl('http://localhost:8055/api/v1'), isTrue);
    expect(
      InternetHealthService.isLocalUrl('https://teklif.gudeteknoloji.com/api/v1'),
      isFalse,
    );
    // flutter run -d chrome: yerel geliştirme sunucusu, API canlıya iletilir.
    expect(InternetHealthService.isLocalUrl('http://localhost:55507/api/v1'), isFalse);
  });

  testWidgets('sunucu sonradan açılınca kendiliğinden uygulamaya geçer', (
    tester,
  ) async {
    final server = _FakeServer(false);
    await pump(tester, server);
    expect(find.text('Sunucuya ulaşılamıyor'), findsOneWidget);

    server.up = true;
    await tester.pump(InternetHealthService.retryInterval);
    await tester.pump();
    expect(find.text('UYGULAMA'), findsOneWidget);
    expect(server.calls, greaterThanOrEqualTo(2));
  });

  testWidgets('sunucu açıksa doğrudan uygulama', (tester) async {
    await pump(tester, _FakeServer(true));
    expect(find.text('UYGULAMA'), findsOneWidget);
  });
}
