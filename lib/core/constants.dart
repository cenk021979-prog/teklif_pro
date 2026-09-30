import 'package:flutter/foundation.dart';

class AppConstants {
  /// Canlı API (bkz. docs/operations/production_go_live.md).
  static const liveApiBaseUrl = 'https://teklif.gudeteknoloji.com/api/v1';

  /// Yalnız geliştirme: `--dart-define=API_BASE_URL=http://127.0.0.1:8055/api/v1`
  /// ile bu bilgisayardaki sunucuya (baslat.bat) bağlanılır.
  static const localApiBaseUrl = 'http://127.0.0.1:8055/api/v1';

  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL');
    if (fromEnv.isNotEmpty) {
      return fromEnv;
    }
    // Web: API ile aynı köken. Sunucuda https://teklif.gudeteknoloji.com/api/v1;
    // `flutter run -d chrome` ile web_dev_config.yaml /api/'yi canlıya iletir.
    if (kIsWeb) {
      return '${Uri.base.origin}/api/v1';
    }
    // Windows / Android / iOS: canlı sunucu.
    return liveApiBaseUrl;
  }

  // Sunucuda karşılığı olmayan özellikler kapalı: kayıt ucu yok (hesapları
  // yönetici `teklifpro-admin` ile açar); cihaz oturumu / karekod girişi ve
  // web push uçları yok. Sunucu desteği gelince açılır.
  static const selfRegistration = false;
  static const deviceSessions = false;
  static const pushNotifications = false;

  static const String tokenKey = 'auth_token';
  static const String userKey = 'auth_user';
  static const String notificationPrefix = 'notification_topic_';
}
