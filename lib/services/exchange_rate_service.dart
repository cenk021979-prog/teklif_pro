import 'dart:convert';

import 'package:dio/dio.dart';
import '../core/api_client.dart';
import '../core/storage.dart';
import '../models/exchange_rate_snapshot.dart';

class ExchangeRateService {
  final Dio? _client;

  ExchangeRateService({Dio? client}) : _client = client;

  Dio get _dio => _client ?? ApiClient.instance;

  Future<ExchangeRateSnapshot> getEurTry() async {
    try {
      final res = await _dio.get('/exchange-rates/eur-try');
      final snapshot = ExchangeRateSnapshot.fromJson(res.data as Map<String, dynamic>);
      await Storage.saveLastEurTry(jsonEncode(snapshot.toJson()));
      return snapshot;
    } catch (_) {
      final cachedJson = Storage.getLastEurTry();
      if (cachedJson != null) {
        try {
          final data = jsonDecode(cachedJson) as Map<String, dynamic>;
          final cached = ExchangeRateSnapshot.fromJson(data);
          return ExchangeRateSnapshot(
            baseCurrency: cached.baseCurrency,
            quoteCurrency: cached.quoteCurrency,
            rate: cached.rate,
            rateDate: cached.rateDate,
            source: cached.source.contains('Önbellek')
                ? cached.source
                : '${cached.source} (Yerel Çevrimdışı Önbellek)',
            stale: true,
          );
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<ExchangeRateSnapshot> getUsdTry() async {
    try {
      final res = await _dio.get('/exchange-rates/usd-try');
      final snapshot = ExchangeRateSnapshot.fromJson(res.data as Map<String, dynamic>);
      await Storage.saveLastUsdTry(jsonEncode(snapshot.toJson()));
      return snapshot;
    } catch (_) {
      final cachedJson = Storage.getLastUsdTry();
      if (cachedJson != null) {
        try {
          final data = jsonDecode(cachedJson) as Map<String, dynamic>;
          final cached = ExchangeRateSnapshot.fromJson(data);
          return ExchangeRateSnapshot(
            baseCurrency: cached.baseCurrency,
            quoteCurrency: cached.quoteCurrency,
            rate: cached.rate,
            rateDate: cached.rateDate,
            source: cached.source.contains('Önbellek')
                ? cached.source
                : '${cached.source} (Yerel Çevrimdışı Önbellek)',
            stale: true,
          );
        } catch (_) {}
      }
      rethrow;
    }
  }
}

