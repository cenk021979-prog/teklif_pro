import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/api_client.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/user.dart';
import 'package:teklif_pro/providers/auth_provider.dart';

/// Sunucu veri uçlarında token ister: oturum ortasında gelen 401 kullanıcıyı
/// girişe döndürür; yanlış şifrenin 401'i oturum düşmesi sayılmaz.
DioException _error(String path, int status) {
  final options = RequestOptions(path: path);
  return DioException(
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: status),
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
  });

  test('401 veri ucunda oturum düşmesidir; girişte ve 403\'te değil', () {
    expect(ApiClient.isSessionExpired(_error('/customers/', 401)), isTrue);
    expect(ApiClient.isSessionExpired(_error('/auth/login', 401)), isFalse);
    expect(
      ApiClient.isSessionExpired(_error('/system/external-backup', 403)),
      isFalse,
    );
    expect(ApiClient.isSessionExpired(_error('/customers/', 500)), isFalse);
  });

  test(
    'oturum düşünce token silinir, kullanıcı çıkar, açıklama görünür',
    () async {
      final auth = AuthProvider();
      addTearDown(auth.dispose);
      await auth.completeExternalLogin(
        accessToken: 'eski-token',
        user: User(id: 1, email: 'cenk@local.dev', fullName: 'Cenk'),
      );
      expect(auth.isLoggedIn, isTrue);
      expect(Storage.getToken(), 'eski-token');

      ApiClient.onUnauthorized!();
      await Future<void>.delayed(Duration.zero);

      expect(auth.isLoggedIn, isFalse);
      expect(Storage.getToken(), isNull);
      expect(auth.error, contains('Oturum süresi doldu'));
    },
  );

  test('dispose kendi geri çağrısını kaldırır', () {
    final auth = AuthProvider();
    expect(ApiClient.onUnauthorized, isNotNull);
    auth.dispose();
    expect(ApiClient.onUnauthorized, isNull);
  });
}
