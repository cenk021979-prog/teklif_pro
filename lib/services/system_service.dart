import '../core/api_client.dart';

/// Yedek & Sistem uçları (TP-020). Yalnız yerel sunucu; bulut yok.
class SystemService {
  Map<String, dynamic> _map(Object? data) =>
      Map<String, dynamic>.from(data as Map);

  Future<Map<String, dynamic>> status() async =>
      _map((await ApiClient.instance.get('/system/status')).data);

  Future<Map<String, dynamic>> backupNow() async =>
      _map((await ApiClient.instance.post('/system/backup-now')).data);

  Future<Map<String, dynamic>> testExternal(String path) async => _map(
    (await ApiClient.instance.post(
      '/system/external-backup/test',
      data: {'path': path},
    )).data,
  );

  Future<Map<String, dynamic>> setExternal({
    required bool enabled,
    String? path,
  }) async => _map(
    (await ApiClient.instance.put(
      '/system/external-backup',
      data: {'enabled': enabled, 'path': path},
    )).data,
  );

  Future<void> feedback({
    required String screen,
    required String text,
    required String appVersion,
  }) async {
    await ApiClient.instance.post(
      '/system/feedback',
      data: {'screen': screen, 'text': text, 'app_version': appVersion},
    );
  }
}
