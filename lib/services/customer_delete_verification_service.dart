import 'customer_delete_service.dart';

class CustomerDeleteVerificationChallenge {
  final String requestId;
  final String maskedEmail;
  final int expiresInSeconds;
  final int resendAfterSeconds;

  const CustomerDeleteVerificationChallenge({
    required this.requestId,
    required this.maskedEmail,
    required this.expiresInSeconds,
    required this.resendAfterSeconds,
  });

  factory CustomerDeleteVerificationChallenge.fromJson(
    Map<String, dynamic> json,
  ) {
    return CustomerDeleteVerificationChallenge(
      requestId: json['request_id'] as String,
      maskedEmail: (json['masked_email'] ?? '') as String,
      expiresInSeconds: (json['expires_in'] as num? ?? 0).toInt(),
      resendAfterSeconds: (json['resend_after'] as num? ?? 0).toInt(),
    );
  }
}

class CustomerDeleteVerificationService {
  // Teklif Pro sunucusunda doğrulama ucu yok; eski PHP çağrısı kullanılmaz.
  // Doğrulama desteği gelene kadar hiçbir silme isteği gönderilmez.
  static const _unsupportedMessage =
      'Bu sunucuda müşteri silme doğrulaması desteklenmiyor. '
      'Müşteri ve bağlı kayıtlar silinmedi.';

  Future<CustomerDeleteVerificationChallenge> sendCode({
    required int customerId,
    required String companyName,
  }) async {
    throw const CustomerDeleteVerificationException(_unsupportedMessage);
  }

  Future<CustomerDeleteImpact> verifyAndDelete({
    required String requestId,
    required String code,
  }) async {
    throw const CustomerDeleteVerificationException(_unsupportedMessage);
  }
}

class CustomerDeleteVerificationException implements Exception {
  final String message;

  const CustomerDeleteVerificationException(this.message);

  @override
  String toString() => message;
}
