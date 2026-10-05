import '../core/api_client.dart';

/// TP-021: sunucu ayarları (standart servis bedeli).
class ServiceSettingsService {
  /// KDV hariç standart servis bedeli (TL). Sunucu tek kaynaktır.
  Future<double> getStandardFeeTry() async {
    final res = await ApiClient.instance.get('/settings/service');
    return ((res.data as Map)['standard_fee_try'] as num).toDouble();
  }

  Future<double> setStandardFeeTry(double value) async {
    final res = await ApiClient.instance.put(
      '/settings/service',
      data: {'standard_fee_try': value},
    );
    return ((res.data as Map)['standard_fee_try'] as num).toDouble();
  }
}
