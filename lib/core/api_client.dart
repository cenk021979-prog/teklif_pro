import 'package:dio/dio.dart';
import 'constants.dart';
import 'storage.dart';

class ApiClient {
  static final Dio _dio = _buildDio();

  /// Oturum ortasında sunucu 401 dönerse (token süresi doldu ya da geçersiz)
  /// çağrılır; AuthProvider oturumu kapatır ve kullanıcı girişe döner.
  static void Function()? onUnauthorized;

  /// Giriş denemesinin kendi 401'i (yanlış şifre) oturum düşmesi sayılmaz.
  static bool isSessionExpired(DioException error) =>
      error.response?.statusCode == 401 &&
      !error.requestOptions.path.contains('/auth/login');

  static Dio _buildDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl: AppConstants.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        headers: {'Content-Type': 'application/json'},
      ),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = Storage.getToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          if (isSessionExpired(error)) onUnauthorized?.call();
          handler.next(error);
        },
      ),
    );
    return dio;
  }

  static Dio get instance => _dio;
}
