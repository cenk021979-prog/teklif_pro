import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teklif_pro/core/storage.dart';
import 'package:teklif_pro/models/exchange_rate_snapshot.dart';
import 'package:teklif_pro/services/exchange_rate_service.dart';

Dio _createMockDio({Map<String, dynamic>? mockResponse, bool shouldFail = false}) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (shouldFail) {
          handler.reject(
            DioException(
              requestOptions: options,
              error: 'Connection failed',
              type: DioExceptionType.connectionError,
            ),
          );
        } else {
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: mockResponse ?? {
                'base_currency': options.path.contains('usd') ? 'USD' : 'EUR',
                'quote_currency': 'TRY',
                'rate': options.path.contains('usd') ? 34.80 : 38.50,
                'rate_date': '2026-09-21',
                'source': 'TCMB',
                'stale': false,
              },
            ),
          );
        }
      },
    ),
  );
  return dio;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ExchangeRateSnapshot', () {
    test('serializes to JSON and deserializes correctly', () {
      final snapshot = ExchangeRateSnapshot(
        baseCurrency: 'USD',
        quoteCurrency: 'TRY',
        rate: 34.85,
        rateDate: DateTime(2026, 9, 21),
        source: 'TCMB',
        stale: false,
      );

      final json = snapshot.toJson();
      expect(json['base_currency'], 'USD');
      expect(json['quote_currency'], 'TRY');
      expect(json['rate'], 34.85);
      expect(json['rate_date'], '2026-09-21');
      expect(json['source'], 'TCMB');
      expect(json['stale'], false);

      final restored = ExchangeRateSnapshot.fromJson(json);
      expect(restored.baseCurrency, 'USD');
      expect(restored.quoteCurrency, 'TRY');
      expect(restored.rate, 34.85);
      expect(restored.rateDate.year, 2026);
      expect(restored.rateDate.month, 9);
      expect(restored.rateDate.day, 21);
      expect(restored.source, 'TCMB');
      expect(restored.stale, false);
    });

    test('deserializes stale flag when present', () {
      final json = {
        'base_currency': 'EUR',
        'quote_currency': 'TRY',
        'rate': 38.20,
        'rate_date': '2026-09-20',
        'source': 'TCMB (Kalıcı Önbellek)',
        'stale': true,
      };

      final snapshot = ExchangeRateSnapshot.fromJson(json);
      expect(snapshot.baseCurrency, 'EUR');
      expect(snapshot.rate, 38.20);
      expect(snapshot.stale, true);
      expect(snapshot.source, 'TCMB (Kalıcı Önbellek)');
    });

    test('defaults stale to false when omitted in JSON', () {
      final json = {
        'base_currency': 'USD',
        'quote_currency': 'TRY',
        'rate': 34.50,
        'rate_date': '2026-09-19',
        'source': 'TCMB',
      };

      final snapshot = ExchangeRateSnapshot.fromJson(json);
      expect(snapshot.stale, false);
    });
  });

  group('Storage offline exchange rate caching', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Storage.init();
    });

    test('saves and retrieves USD/TRY cached snapshot', () async {
      final snapshot = ExchangeRateSnapshot(
        baseCurrency: 'USD',
        quoteCurrency: 'TRY',
        rate: 34.75,
        rateDate: DateTime(2026, 9, 21),
        source: 'TCMB',
      );

      await Storage.saveLastUsdTry(jsonEncode(snapshot.toJson()));
      final cachedJson = Storage.getLastUsdTry();
      expect(cachedJson, isNotNull);

      final parsed = ExchangeRateSnapshot.fromJson(
        jsonDecode(cachedJson!) as Map<String, dynamic>,
      );
      expect(parsed.baseCurrency, 'USD');
      expect(parsed.rate, 34.75);
    });

    test('saves and retrieves EUR/TRY cached snapshot', () async {
      final snapshot = ExchangeRateSnapshot(
        baseCurrency: 'EUR',
        quoteCurrency: 'TRY',
        rate: 38.10,
        rateDate: DateTime(2026, 9, 21),
        source: 'TCMB',
      );

      await Storage.saveLastEurTry(jsonEncode(snapshot.toJson()));
      final cachedJson = Storage.getLastEurTry();
      expect(cachedJson, isNotNull);

      final parsed = ExchangeRateSnapshot.fromJson(
        jsonDecode(cachedJson!) as Map<String, dynamic>,
      );
      expect(parsed.baseCurrency, 'EUR');
      expect(parsed.rate, 38.10);
    });
  });

  group('ExchangeRateService online & offline fallback', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Storage.init();
      await Storage.remove(Storage.lastUsdTryKey);
      await Storage.remove(Storage.lastEurTryKey);
    });

    test('online fetch caches rates to Storage', () async {
      final onlineDio = _createMockDio();
      final service = ExchangeRateService(client: onlineDio);

      final usd = await service.getUsdTry();
      expect(usd.rate, 34.80);
      expect(usd.stale, isFalse);
      expect(Storage.getLastUsdTry(), isNotNull);

      final eur = await service.getEurTry();
      expect(eur.rate, 38.50);
      expect(eur.stale, isFalse);
      expect(Storage.getLastEurTry(), isNotNull);
    });

    test('returns cached snapshot with stale=true when network fails and cache exists', () async {
      final initialSnapshot = ExchangeRateSnapshot(
        baseCurrency: 'USD',
        quoteCurrency: 'TRY',
        rate: 34.90,
        rateDate: DateTime(2026, 9, 20),
        source: 'TCMB',
      );
      await Storage.saveLastUsdTry(jsonEncode(initialSnapshot.toJson()));

      final failingDio = _createMockDio(shouldFail: true);
      final service = ExchangeRateService(client: failingDio);
      final fallbackSnapshot = await service.getUsdTry();

      expect(fallbackSnapshot.baseCurrency, 'USD');
      expect(fallbackSnapshot.rate, 34.90);
      expect(fallbackSnapshot.stale, isTrue);
      expect(fallbackSnapshot.source, contains('Yerel Çevrimdışı Önbellek'));
    });

    test('returns cached EUR snapshot with stale=true when network fails and cache exists', () async {
      final initialSnapshot = ExchangeRateSnapshot(
        baseCurrency: 'EUR',
        quoteCurrency: 'TRY',
        rate: 38.45,
        rateDate: DateTime(2026, 9, 20),
        source: 'TCMB',
      );
      await Storage.saveLastEurTry(jsonEncode(initialSnapshot.toJson()));

      final failingDio = _createMockDio(shouldFail: true);
      final service = ExchangeRateService(client: failingDio);
      final fallbackSnapshot = await service.getEurTry();

      expect(fallbackSnapshot.baseCurrency, 'EUR');
      expect(fallbackSnapshot.rate, 38.45);
      expect(fallbackSnapshot.stale, isTrue);
      expect(fallbackSnapshot.source, contains('Yerel Çevrimdışı Önbellek'));
    });

    test('rethrows error when network fails and no cached snapshot exists', () async {
      final failingDio = _createMockDio(shouldFail: true);
      final service = ExchangeRateService(client: failingDio);
      expect(() => service.getUsdTry(), throwsA(isA<DioException>()));
      expect(() => service.getEurTry(), throwsA(isA<DioException>()));
    });
  });
}
