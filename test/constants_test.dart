import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/core/constants.dart';

/// Canlıya geçiş: --dart-define verilmeyen her derleme canlı sunucuya bağlanır;
/// yerel sunucu yalnız API_BASE_URL ile açıkça seçilir.
void main() {
  test('varsayılan API adresi canlı sunucu', () {
    expect(AppConstants.baseUrl, AppConstants.liveApiBaseUrl);
    expect(AppConstants.liveApiBaseUrl, startsWith('https://teklif.gudeteknoloji.com/'));
  });

  test('sunucuda karşılığı olmayan özellikler kapalı', () {
    expect(AppConstants.selfRegistration, isFalse);
    expect(AppConstants.deviceSessions, isFalse);
    expect(AppConstants.pushNotifications, isFalse);
  });
}
