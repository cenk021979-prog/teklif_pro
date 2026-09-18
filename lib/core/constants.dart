import 'package:flutter/foundation.dart';

class AppConstants {
  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL');
    if (fromEnv.isNotEmpty) {
      return fromEnv;
    }
    if (kIsWeb) {
      final host = Uri.base.host;
      if (host == '127.0.0.1' || host == 'localhost') {
        return 'http://$host:8055/api/v1';
      }
    }
    return 'https://teklif.gudeteknoloji.com.tr/api/v1';
  }

  static const String websiteUrl = 'https://www.gudeteknoloji.com.tr';
  static const String tokenKey = 'auth_token';
  static const String userKey = 'auth_user';
  static const String notificationPrefix = 'notification_topic_';
}
